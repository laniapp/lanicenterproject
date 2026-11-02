import dns from 'dns/promises';
import http from 'http';
import https from 'https';
import type { AuditFinding } from '../securityAuditService.js';

type FetchFn = (url: string) => Promise<{
  status: number;
  headers: http.IncomingHttpHeaders;
  body: string;
  finalUrl: string;
}>;

function headerVal(headers: http.IncomingHttpHeaders, name: string): string {
  const v = headers[name.toLowerCase()];
  if (Array.isArray(v)) return v.join(', ');
  return String(v || '').trim();
}

async function txtRecords(name: string): Promise<string[]> {
  try {
    const rows = await dns.resolveTxt(name);
    return rows.map((parts) => parts.join(''));
  } catch {
    return [];
  }
}

/** example.com, then parent zones, stopping before a single public suffix label. */
function zoneNames(hostname: string): string[] {
  const labels = hostname.replace(/\.$/, '').toLowerCase().split('.').filter(Boolean);
  const names: string[] = [];
  for (let i = 0; i < labels.length; i++) {
    const name = labels.slice(i).join('.');
    if (name.split('.').length < 2) break;
    names.push(name);
  }
  return names;
}

async function hasCname(name: string): Promise<boolean> {
  try {
    const rows = await dns.resolveCname(name);
    return rows.length > 0;
  } catch {
    return false;
  }
}

async function hasOwnMx(name: string): Promise<boolean> {
  try {
    const rows = await dns.resolveMx(name);
    return rows.length > 0;
  } catch {
    return false;
  }
}

export async function collectDnsEmailFindings(hostname: string): Promise<AuditFinding[]> {
  const findings: AuditFinding[] = [];
  const root = hostname.replace(/^www\./i, '');
  const zones = zoneNames(root);

  let spfHit: { name: string; value: string } | null = null;
  for (const name of zones) {
    const hit = (await txtRecords(name)).find((t) => /v=spf1/i.test(t));
    if (hit) {
      spfHit = { name, value: hit };
      break;
    }
  }
  if (!spfHit) {
    findings.push({
      id: 'dns-spf-missing',
      severity: 'medium',
      category: 'email-dns',
      title: 'SPF record missing',
      detail: `No TXT v=spf1 on ${root}`,
      remediation: 'Add an SPF TXT record to reduce spoofing risk.'
    });
  } else if (spfHit.name !== root) {
    const alias = await hasCname(root);
    const ownMx = alias ? false : await hasOwnMx(root);
    if (ownMx) {
      findings.push({
        id: 'dns-spf-missing',
        severity: 'medium',
        category: 'email-dns',
        title: 'SPF record missing',
        detail: `No TXT v=spf1 on ${root}, which has MX. Parent ${spfHit.name} SPF does not cover it.`,
        remediation: 'Publish SPF on this mail host.'
      });
    } else {
      findings.push({
        id: 'dns-spf-ok',
        severity: 'info',
        category: 'email-dns',
        title: 'SPF present',
        detail: `${root} is ${alias ? 'a CNAME alias' : 'not a mail host'}; SPF is on ${spfHit.name}: ${spfHit.value.slice(0, 120)}`
      });
    }
  } else {
    findings.push({
      id: 'dns-spf-ok',
      severity: 'info',
      category: 'email-dns',
      title: 'SPF present',
      detail: spfHit.value.slice(0, 160)
    });
  }

  let dmarcHit: { name: string; value: string } | null = null;
  for (const name of zones) {
    const hit = (await txtRecords(`_dmarc.${name}`)).find((t) => /v=DMARC1/i.test(t));
    if (hit) {
      dmarcHit = { name, value: hit };
      break;
    }
  }
  if (!dmarcHit) {
    findings.push({
      id: 'dns-dmarc-missing',
      severity: 'medium',
      category: 'email-dns',
      title: 'DMARC record missing',
      detail: `No _dmarc.${root}`,
      remediation: 'Publish a DMARC policy (at least p=none, then quarantine/reject).'
    });
  } else {
    const weak = /p\s*=\s*none/i.test(dmarcHit.value);
    const inherited = dmarcHit.name === root ? '' : ` (organizational domain ${dmarcHit.name})`;
    findings.push({
      id: weak ? 'dns-dmarc-none' : 'dns-dmarc-ok',
      severity: weak ? 'low' : 'info',
      category: 'email-dns',
      title: weak ? 'DMARC policy is p=none' : 'DMARC present',
      detail: `${dmarcHit.value.slice(0, 140)}${inherited}`,
      remediation: weak ? 'Move toward p=quarantine or p=reject once SPF/DKIM are solid.' : undefined
    });
  }

  const selectors = ['default', 'google', 'selector1', 'selector2', 's1', 'k1'];
  let dkimFound = false;
  for (const sel of selectors) {
    const rows = await txtRecords(`${sel}._domainkey.${root}`);
    if (rows.some((t) => /v=DKIM1|p=/i.test(t))) {
      dkimFound = true;
      findings.push({
        id: `dns-dkim-${sel}`,
        severity: 'info',
        category: 'email-dns',
        title: `DKIM selector found (${sel})`,
        detail: `${sel}._domainkey.${root}`
      });
      break;
    }
  }
  if (!dkimFound) {
    findings.push({
      id: 'dns-dkim-unchecked',
      severity: 'info',
      category: 'email-dns',
      title: 'DKIM not detected (common selectors)',
      detail: `Tried: ${selectors.join(', ')}`,
      remediation: 'If you send mail, publish DKIM for your ESP selector.'
    });
  }

  const lookupCaa = async (name: string, resolver?: dns.Resolver) => {
    try {
      const caa = resolver ? await resolver.resolveCaa(name) : await dns.resolveCaa(name);
      return caa?.length ? caa : null;
    } catch {
      return null;
    }
  };
  let caaHit: { name: string; caa: any[] } | null = null;
  for (const name of zones) {
    const caa = await lookupCaa(name);
    if (caa) {
      caaHit = { name, caa };
      break;
    }
  }
  // systemd-resolved on the homeserver answers CAA with NODATA. Fall back to public DNS.
  if (!caaHit) {
    const pub = new dns.Resolver();
    pub.setServers(['1.1.1.1', '8.8.8.8']);
    for (const name of zones) {
      const caa = await lookupCaa(name, pub);
      if (caa) {
        caaHit = { name, caa };
        break;
      }
    }
  }
  if (!caaHit) {
    findings.push({
      id: 'dns-caa-missing',
      severity: 'low',
      category: 'dns',
      title: 'CAA record missing',
      detail: `No CAA for ${root}`,
      remediation: 'Add CAA to limit which CAs may issue certificates.'
    });
  } else {
    const inherited = caaHit.name === root ? '' : ` via ${caaHit.name}`;
    findings.push({
      id: 'dns-caa-ok',
      severity: 'info',
      category: 'dns',
      title: 'CAA present',
      detail:
        caaHit.caa
          .slice(0, 4)
          .map((c: any) => `${c.critical || 0} ${c.issue || c.issuewild || c.iodef || ''}`)
          .join('; ') + inherited
    });
  }

  findings.push({
    id: 'dns-dnssec-unchecked',
    severity: 'info',
    category: 'dns',
    title: 'DNSSEC not verified by this scanner',
    detail: 'Node DNS APIs do not expose AD flags here; verify DNSSEC at your DNS host.'
  });

  return findings;
}

export async function collectWellKnownFindings(
  origin: string,
  fetchOnce: FetchFn
): Promise<AuditFinding[]> {
  const findings: AuditFinding[] = [];
  try {
    const sec = await fetchOnce(`${origin}/.well-known/security.txt`);
    if (sec.status >= 200 && sec.status < 400 && /Contact:/i.test(sec.body)) {
      findings.push({
        id: 'wellknown-security-txt',
        severity: 'info',
        category: 'well-known',
        title: 'security.txt present',
        detail: '/.well-known/security.txt'
      });
    } else {
      findings.push({
        id: 'wellknown-security-txt-missing',
        severity: 'low',
        category: 'well-known',
        title: 'security.txt missing',
        detail: 'No usable /.well-known/security.txt',
        remediation: 'Publish security.txt with a Contact for vulnerability disclosure.'
      });
    }
  } catch {
    findings.push({
      id: 'wellknown-security-txt-missing',
      severity: 'low',
      category: 'well-known',
      title: 'security.txt missing',
      detail: 'Fetch failed for /.well-known/security.txt'
    });
  }

  try {
    const cp = await fetchOnce(`${origin}/.well-known/change-password`);
    if (cp.status >= 200 && cp.status < 400) {
      findings.push({
        id: 'wellknown-change-password',
        severity: 'info',
        category: 'well-known',
        title: 'change-password well-known present',
        detail: `HTTP ${cp.status}`
      });
    }
  } catch {
    /* optional */
  }

  return findings;
}

export function collectCspFindings(cspRaw: string, hasXfo: boolean): AuditFinding[] {
  const findings: AuditFinding[] = [];
  const csp = String(cspRaw || '').trim();
  if (!csp) return findings;

  const scriptSrc = csp.match(/script-src\s+([^;]+)/i)?.[1] || '';
  if (/unsafe-inline/i.test(scriptSrc) || (/unsafe-inline/i.test(csp) && !scriptSrc)) {
    findings.push({
      id: 'csp-unsafe-inline',
      severity: 'medium',
      category: 'headers',
      title: 'CSP allows unsafe-inline scripts',
      detail: scriptSrc || csp.slice(0, 120),
      remediation: 'Prefer nonces/hashes; avoid script-src unsafe-inline.'
    });
  }
  if (/unsafe-eval/i.test(scriptSrc) || /unsafe-eval/i.test(csp)) {
    findings.push({
      id: 'csp-unsafe-eval',
      severity: 'medium',
      category: 'headers',
      title: 'CSP allows unsafe-eval',
      detail: scriptSrc || csp.slice(0, 120),
      remediation: 'Remove unsafe-eval from script-src where possible.'
    });
  }
  if (/\*\s|script-src[^;]*\*/i.test(csp) && /script-src\s+[^;]*\*/i.test(csp)) {
    findings.push({
      id: 'csp-script-star',
      severity: 'high',
      category: 'headers',
      title: 'CSP script-src allows *',
      detail: scriptSrc,
      remediation: 'Pin script-src to trusted hosts only.'
    });
  }
  if (!/frame-ancestors/i.test(csp) && !hasXfo) {
    findings.push({
      id: 'csp-frame-ancestors-missing',
      severity: 'medium',
      category: 'headers',
      title: 'No frame-ancestors and no X-Frame-Options',
      detail: 'Clickjacking mitigations incomplete',
      remediation: 'Add CSP frame-ancestors or X-Frame-Options.'
    });
  }
  return findings;
}

export async function collectCorsReflectionFindings(
  targetUrl: string,
  fetchWithOrigin: (url: string, origin: string, method?: string) => Promise<{
    status: number;
    headers: http.IncomingHttpHeaders;
  }>
): Promise<AuditFinding[]> {
  const findings: AuditFinding[] = [];
  const evil = 'https://evil.example';
  try {
    const res = await fetchWithOrigin(targetUrl, evil, 'GET');
    const acao = headerVal(res.headers, 'access-control-allow-origin');
    const acac = headerVal(res.headers, 'access-control-allow-credentials');
    if (acao === '*' && /true/i.test(acac)) {
      findings.push({
        id: 'cors-star-credentials',
        severity: 'critical',
        category: 'cors',
        title: 'CORS * with credentials',
        detail: `ACAO=${acao}; ACAC=${acac}`,
        remediation: 'Never combine Access-Control-Allow-Origin: * with credentials.'
      });
    } else if (acao === evil || acao === '*') {
      findings.push({
        id: acao === evil ? 'cors-origin-reflect' : 'cors-star',
        severity: acao === evil ? 'high' : 'low',
        category: 'cors',
        title: acao === evil ? 'CORS reflects arbitrary Origin' : 'CORS allows *',
        detail: `ACAO=${acao}`,
        remediation: 'Allow only trusted origins explicitly.'
      });
    } else if (acao) {
      findings.push({
        id: 'cors-restricted',
        severity: 'info',
        category: 'cors',
        title: 'CORS ACAO present (not reflecting probe)',
        detail: acao.slice(0, 120)
      });
    }
  } catch {
    findings.push({
      id: 'cors-probe-skipped',
      severity: 'info',
      category: 'cors',
      title: 'CORS probe skipped',
      detail: 'Could not complete Origin reflection check'
    });
  }
  return findings;
}

export function collectOpenRedirectFindings(html: string, pageOrigin: string): AuditFinding[] {
  const findings: AuditFinding[] = [];
  const params = ['redirect', 'next', 'url', 'return', 'continue', 'returnUrl', 'return_to', 'dest'];
  const re = /(?:href|action)\s*=\s*["']([^"']+)["']/gi;
  let m: RegExpExecArray | null;
  const hits: string[] = [];
  while ((m = re.exec(html)) && hits.length < 12) {
    const raw = m[1];
    try {
      const u = new URL(raw, pageOrigin);
      for (const p of params) {
        const v = u.searchParams.get(p);
        if (!v) continue;
        if (/^https?:\/\//i.test(v)) {
          const dest = new URL(v);
          if (dest.origin !== new URL(pageOrigin).origin) {
            hits.push(`${p}=${v.slice(0, 80)}`);
          }
        }
      }
    } catch {
      /* ignore */
    }
  }
  if (hits.length) {
    findings.push({
      id: 'open-redirect-params',
      severity: 'medium',
      category: 'content',
      title: 'Possible open-redirect parameters in links/forms',
      detail: hits.slice(0, 5).join(' | '),
      remediation: 'Validate redirect targets against an allowlist; never accept absolute external URLs blindly.'
    });
  }
  return findings;
}

/** Lightweight https GET with custom Origin (SSRF already validated on URL). */
export function fetchWithOrigin(
  target: string,
  origin: string,
  method = 'GET'
): Promise<{ status: number; headers: http.IncomingHttpHeaders }> {
  return new Promise((resolve, reject) => {
    const u = new URL(target);
    const req = https.request(
      {
        protocol: u.protocol,
        hostname: u.hostname,
        port: u.port || 443,
        path: `${u.pathname}${u.search}`,
        method,
        headers: {
          Origin: origin,
          'User-Agent': 'LaniCenter-SecurityAudit/2.0 (+passive; cors-probe)',
          Accept: '*/*'
        },
        timeout: 10000,
        rejectUnauthorized: true
      },
      (res) => {
        res.resume();
        resolve({ status: res.statusCode || 0, headers: res.headers });
      }
    );
    req.on('timeout', () => {
      req.destroy();
      reject(new Error('timeout'));
    });
    req.on('error', reject);
    req.end();
  });
}
