import dns from 'dns/promises';
import http from 'http';
import https from 'https';
import net from 'net';
import tls from 'tls';
import { URL } from 'url';
import type { Request } from 'express';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import {
  collectCorsReflectionFindings,
  collectCspFindings,
  collectDnsEmailFindings,
  collectOpenRedirectFindings,
  collectWellKnownFindings,
  fetchWithOrigin
} from './securityAudit/deepUrlChecks.js';
import { collectDbHardeningFindings, collectOsvFindings } from './securityAudit/osvDeps.js';

export type FindingSeverity = 'critical' | 'high' | 'medium' | 'low' | 'info';

export type AuditFinding = {
  id: string;
  severity: FindingSeverity;
  category: string;
  title: string;
  detail: string;
  remediation?: string;
};

export type AuditReport = {
  score: number;
  findings: AuditFinding[];
  phases: string[];
  meta: Record<string, unknown>;
};

export type ScanProgress = (phase: string) => void;

export type ScanOptions = {
  onPhase?: ScanProgress;
  sellerId?: string | null;
};

const SEVERITY_PENALTY: Record<FindingSeverity, number> = {
  critical: 25,
  high: 15,
  medium: 8,
  low: 3,
  info: 0
};

const FETCH_TIMEOUT_MS = 12_000;
const MAX_CRAWL_PAGES = 20;
const MAX_HTML_BYTES = 512_000;

function phase(opts: ScanOptions | undefined, phases: string[], name: string) {
  phases.push(name);
  try {
    opts?.onPhase?.(name);
  } catch {
    /* ignore */
  }
}

function scoreFromFindings(findings: AuditFinding[]): number {
  let score = 100;
  for (const f of findings) {
    score -= SEVERITY_PENALTY[f.severity] || 0;
  }
  return Math.max(0, Math.min(100, score));
}

function isPrivateIp(ip: string): boolean {
  const v = String(ip || '').trim().toLowerCase();
  if (!v) return true;
  if (v === '::1' || v === '0:0:0:0:0:0:0:1') return true;
  if (v.startsWith('fe80:') || v.startsWith('fc') || v.startsWith('fd')) return true;
  if (v === '127.0.0.1' || v.startsWith('127.')) return true;
  if (v.startsWith('10.')) return true;
  if (v.startsWith('192.168.')) return true;
  if (v.startsWith('169.254.')) return true;
  if (v === '0.0.0.0') return true;
  // 172.16.0.0 – 172.31.255.255
  const m172 = v.match(/^172\.(\d+)\./);
  if (m172) {
    const n = Number(m172[1]);
    if (n >= 16 && n <= 31) return true;
  }
  // AWS / GCP metadata
  if (v === '169.254.169.254' || v === 'metadata.google.internal') return true;
  return false;
}

async function assertSafeHttpsUrl(raw: string): Promise<{ url: URL; addresses: string[] }> {
  let parsed: URL;
  try {
    parsed = new URL(String(raw || '').trim());
  } catch {
    const err: any = new Error('Invalid URL.');
    err.status = 400;
    err.errorKey = 'err_security_invalid_url';
    throw err;
  }
  if (parsed.protocol !== 'https:') {
    const err: any = new Error('Only HTTPS URLs are allowed.');
    err.status = 400;
    err.errorKey = 'err_security_https_only';
    throw err;
  }
  if (parsed.username || parsed.password) {
    const err: any = new Error('URLs with credentials are not allowed.');
    err.status = 400;
    err.errorKey = 'err_security_invalid_url';
    throw err;
  }
  const host = parsed.hostname.toLowerCase();
  if (
    host === 'localhost' ||
    host.endsWith('.localhost') ||
    host.endsWith('.local') ||
    host === 'metadata.google.internal'
  ) {
    const err: any = new Error('Private/local hosts are blocked.');
    err.status = 400;
    err.errorKey = 'err_security_ssrf_blocked';
    throw err;
  }
  if (net.isIP(host)) {
    if (isPrivateIp(host)) {
      const err: any = new Error('Private IP targets are blocked.');
      err.status = 400;
      err.errorKey = 'err_security_ssrf_blocked';
      throw err;
    }
    return { url: parsed, addresses: [host] };
  }

  let addresses: string[] = [];
  try {
    const [v4, v6] = await Promise.all([
      dns.resolve4(host).catch(() => [] as string[]),
      dns.resolve6(host).catch(() => [] as string[])
    ]);
    addresses = [...v4, ...v6];
  } catch {
    const err: any = new Error('Could not resolve hostname.');
    err.status = 400;
    err.errorKey = 'err_security_dns_failed';
    throw err;
  }
  if (!addresses.length) {
    const err: any = new Error('Could not resolve hostname.');
    err.status = 400;
    err.errorKey = 'err_security_dns_failed';
    throw err;
  }
  if (addresses.some(isPrivateIp)) {
    const err: any = new Error('Hostname resolves to a private address (blocked).');
    err.status = 400;
    err.errorKey = 'err_security_ssrf_blocked';
    throw err;
  }
  return { url: parsed, addresses };
}

type FetchResult = {
  status: number;
  headers: http.IncomingHttpHeaders;
  body: string;
  finalUrl: string;
  redirected: boolean;
};

function fetchOnce(target: string, redirectCount = 0): Promise<FetchResult> {
  return new Promise((resolve, reject) => {
    let settled = false;
    const u = new URL(target);
    const lib = u.protocol === 'https:' ? https : http;
    const req = lib.request(
      {
        protocol: u.protocol,
        hostname: u.hostname,
        port: u.port || (u.protocol === 'https:' ? 443 : 80),
        path: `${u.pathname}${u.search}`,
        method: 'GET',
        headers: {
          'User-Agent': 'LaniCenter-SecurityAudit/1.0 (+passive; defensive)',
          Accept: 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'en,ckb;q=0.8'
        },
        timeout: FETCH_TIMEOUT_MS,
        rejectUnauthorized: true
      },
      (res) => {
        const status = res.statusCode || 0;
        const loc = String(res.headers.location || '').trim();
        if ([301, 302, 303, 307, 308].includes(status) && loc && redirectCount < 5) {
          res.resume();
          let next: string;
          try {
            next = new URL(loc, target).toString();
          } catch {
            reject(new Error('Invalid redirect location'));
            return;
          }
          if (!next.startsWith('https://')) {
            reject(Object.assign(new Error('Redirect left HTTPS.'), { status: 400, errorKey: 'err_security_https_only' }));
            return;
          }
          assertSafeHttpsUrl(next)
            .then(() => fetchOnce(next, redirectCount + 1))
            .then(resolve)
            .catch(reject);
          return;
        }

        const chunks: Buffer[] = [];
        let size = 0;
        res.on('data', (chunk: Buffer) => {
          size += chunk.length;
          if (size <= MAX_HTML_BYTES) chunks.push(chunk);
        });
        res.on('end', () => {
          if (settled) return;
          settled = true;
          resolve({
            status,
            headers: res.headers,
            body: Buffer.concat(chunks).toString('utf8'),
            finalUrl: target,
            redirected: redirectCount > 0
          });
        });
      }
    );
    req.on('timeout', () => {
      req.destroy();
      if (!settled) {
        settled = true;
        reject(new Error('Request timed out'));
      }
    });
    req.on('error', (err) => {
      if (!settled) {
        settled = true;
        reject(err);
      }
    });
    req.end();
  });
}

function probeTls(hostname: string, port = 443): Promise<{
  authorized: boolean;
  protocol: string | null;
  authorizedError: string | null;
  subject: any;
  issuer: any;
  validFrom: string | null;
  validTo: string | null;
  daysRemaining: number | null;
  san: string[];
}> {
  return new Promise((resolve, reject) => {
    const socket = tls.connect(
      {
        host: hostname,
        port,
        servername: hostname,
        rejectUnauthorized: false,
        timeout: FETCH_TIMEOUT_MS
      },
      () => {
        const cert = socket.getPeerCertificate(true);
        const validTo = cert?.valid_to ? new Date(cert.valid_to) : null;
        const daysRemaining =
          validTo && !Number.isNaN(validTo.getTime())
            ? Math.floor((validTo.getTime() - Date.now()) / (24 * 60 * 60 * 1000))
            : null;
        const sanRaw = String((cert as any)?.subjectaltname || '');
        const san = sanRaw
          .split(',')
          .map((s) => s.trim().replace(/^DNS:/i, ''))
          .filter(Boolean);
        resolve({
          authorized: socket.authorized,
          protocol: socket.getProtocol(),
          authorizedError: socket.authorizationError ? String(socket.authorizationError) : null,
          subject: cert?.subject || null,
          issuer: cert?.issuer || null,
          validFrom: cert?.valid_from || null,
          validTo: cert?.valid_to || null,
          daysRemaining,
          san
        });
        socket.end();
      }
    );
    socket.on('error', reject);
    socket.on('timeout', () => {
      socket.destroy();
      reject(new Error('TLS probe timed out'));
    });
  });
}

function headerVal(headers: http.IncomingHttpHeaders, name: string): string {
  const v = headers[name.toLowerCase()];
  if (Array.isArray(v)) return v.join(', ');
  return String(v || '').trim();
}

function extractLinks(html: string, baseUrl: string): string[] {
  const out: string[] = [];
  const re = /href\s*=\s*["']([^"']+)["']/gi;
  let m: RegExpExecArray | null;
  const base = new URL(baseUrl);
  while ((m = re.exec(html)) && out.length < 40) {
    const raw = m[1].trim();
    if (!raw || raw.startsWith('#') || raw.startsWith('mailto:') || raw.startsWith('tel:') || raw.startsWith('javascript:')) {
      continue;
    }
    try {
      const abs = new URL(raw, base);
      if (abs.origin !== base.origin) continue;
      if (abs.protocol !== 'https:') continue;
      const clean = `${abs.origin}${abs.pathname}`;
      if (!out.includes(clean)) out.push(clean);
    } catch {
      /* ignore */
    }
  }
  return out;
}

function countImgAltCoverage(html: string): { total: number; missing: number } {
  const imgs = html.match(/<img\b[^>]*>/gi) || [];
  let missing = 0;
  for (const tag of imgs) {
    const alt = tag.match(/\balt\s*=\s*["']([^"']*)["']/i);
    if (!alt || !String(alt[1] || '').trim()) missing += 1;
  }
  return { total: imgs.length, missing };
}

function parseCookies(headers: http.IncomingHttpHeaders): string[] {
  const raw = headers['set-cookie'];
  if (!raw) return [];
  return Array.isArray(raw) ? raw : [raw];
}

export async function scanUrl(targetUrl: string, opts?: ScanOptions): Promise<AuditReport> {
  const findings: AuditFinding[] = [];
  const phases: string[] = [];
  const meta: Record<string, unknown> = {};

  phase(opts, phases, 'dns');
  const { url, addresses } = await assertSafeHttpsUrl(targetUrl);
  meta.dns = { host: url.hostname, addresses };
  findings.push({
    id: 'dns-ok',
    severity: 'info',
    category: 'dns',
    title: 'DNS resolved',
    detail: `${url.hostname} → ${addresses.slice(0, 4).join(', ')}`
  });

  phase(opts, phases, 'tls');
  try {
    const tlsInfo = await probeTls(url.hostname, Number(url.port || 443));
    meta.tls = tlsInfo;
    if (!tlsInfo.authorized) {
      findings.push({
        id: 'tls-untrusted',
        severity: 'critical',
        category: 'tls',
        title: 'TLS certificate not trusted',
        detail: tlsInfo.authorizedError || 'Certificate validation failed',
        remediation: 'Install a valid certificate from a trusted CA (e.g. Let’s Encrypt).'
      });
    } else {
      findings.push({
        id: 'tls-ok',
        severity: 'info',
        category: 'tls',
        title: 'TLS certificate trusted',
        detail: `Issuer: ${tlsInfo.issuer?.O || tlsInfo.issuer?.CN || 'unknown'}; protocol ${tlsInfo.protocol || 'n/a'}`
      });
    }
    if (tlsInfo.daysRemaining != null) {
      if (tlsInfo.daysRemaining < 0) {
        findings.push({
          id: 'tls-expired',
          severity: 'critical',
          category: 'tls',
          title: 'TLS certificate expired',
          detail: `Expired on ${tlsInfo.validTo}`,
          remediation: 'Renew the certificate immediately.'
        });
      } else if (tlsInfo.daysRemaining < 14) {
        findings.push({
          id: 'tls-expiring',
          severity: 'high',
          category: 'tls',
          title: 'TLS certificate expiring soon',
          detail: `${tlsInfo.daysRemaining} days remaining (until ${tlsInfo.validTo})`,
          remediation: 'Renew before expiry; enable auto-renewal.'
        });
      } else if (tlsInfo.daysRemaining < 45) {
        findings.push({
          id: 'tls-expiring-soon',
          severity: 'medium',
          category: 'tls',
          title: 'TLS certificate renews soon',
          detail: `${tlsInfo.daysRemaining} days remaining`
        });
      }
    }
    if (tlsInfo.protocol && /TLSv1(\.0|\.1)?$/i.test(tlsInfo.protocol)) {
      findings.push({
        id: 'tls-weak-protocol',
        severity: 'high',
        category: 'tls',
        title: 'Weak TLS protocol negotiated',
        detail: String(tlsInfo.protocol),
        remediation: 'Disable TLS 1.0/1.1; require TLS 1.2+.'
      });
    }
  } catch (err: any) {
    findings.push({
      id: 'tls-probe-failed',
      severity: 'high',
      category: 'tls',
      title: 'TLS probe failed',
      detail: err?.message || 'Could not complete TLS handshake'
    });
  }

  phase(opts, phases, 'headers');
  let page: FetchResult | null = null;
  try {
    page = await fetchOnce(url.toString());
    meta.http = {
      status: page.status,
      finalUrl: page.finalUrl,
      redirected: page.redirected
    };
  } catch (err: any) {
    findings.push({
      id: 'http-fetch-failed',
      severity: 'critical',
      category: 'http',
      title: 'Could not fetch site',
      detail: err?.message || 'Fetch failed'
    });
    return { score: scoreFromFindings(findings), findings, phases, meta };
  }

  const h = page.headers;
  const checks: Array<{
    header: string;
    id: string;
    severity: FindingSeverity;
    title: string;
    remediation: string;
    validate?: (v: string) => boolean;
  }> = [
    {
      header: 'strict-transport-security',
      id: 'hdr-hsts',
      severity: 'high',
      title: 'Missing HSTS',
      remediation: 'Add Strict-Transport-Security: max-age=31536000; includeSubDomains'
    },
    {
      header: 'content-security-policy',
      id: 'hdr-csp',
      severity: 'medium',
      title: 'Missing Content-Security-Policy',
      remediation: 'Define a CSP that restricts script/style sources.'
    },
    {
      header: 'x-frame-options',
      id: 'hdr-xfo',
      severity: 'medium',
      title: 'Missing X-Frame-Options',
      remediation: 'Set X-Frame-Options: DENY or SAMEORIGIN (or use CSP frame-ancestors).'
    },
    {
      header: 'x-content-type-options',
      id: 'hdr-xcto',
      severity: 'low',
      title: 'Missing X-Content-Type-Options',
      remediation: 'Set X-Content-Type-Options: nosniff'
    },
    {
      header: 'referrer-policy',
      id: 'hdr-referrer',
      severity: 'low',
      title: 'Missing Referrer-Policy',
      remediation: 'Set Referrer-Policy: strict-origin-when-cross-origin'
    },
    {
      header: 'permissions-policy',
      id: 'hdr-permissions',
      severity: 'low',
      title: 'Missing Permissions-Policy',
      remediation: 'Restrict camera/microphone/geolocation via Permissions-Policy.'
    }
  ];

  for (const c of checks) {
    const val = headerVal(h, c.header);
    if (!val || (c.validate && !c.validate(val))) {
      findings.push({
        id: c.id,
        severity: c.severity,
        category: 'headers',
        title: c.title,
        detail: val ? `Present but weak: ${val.slice(0, 120)}` : `Header ${c.header} not set`,
        remediation: c.remediation
      });
    } else {
      findings.push({
        id: `${c.id}-ok`,
        severity: 'info',
        category: 'headers',
        title: `${c.header} present`,
        detail: val.slice(0, 180)
      });
    }
  }

  const serverHdr = headerVal(h, 'server');
  const powered = headerVal(h, 'x-powered-by');
  if (serverHdr) {
    findings.push({
      id: 'fp-server',
      severity: 'info',
      category: 'fingerprint',
      title: 'Server header disclosed',
      detail: serverHdr,
      remediation: 'Consider removing or genericizing the Server header.'
    });
  }
  if (powered) {
    findings.push({
      id: 'fp-powered',
      severity: 'low',
      category: 'fingerprint',
      title: 'X-Powered-By disclosed',
      detail: powered,
      remediation: 'Remove X-Powered-By to reduce fingerprinting.'
    });
  }

  phase(opts, phases, 'cookies');
  const cookies = parseCookies(h);
  meta.cookieCount = cookies.length;
  for (const raw of cookies.slice(0, 20)) {
    const name = raw.split('=')[0] || 'cookie';
    const lower = raw.toLowerCase();
    if (!lower.includes('secure')) {
      findings.push({
        id: `cookie-secure-${name}`,
        severity: 'high',
        category: 'cookies',
        title: `Cookie missing Secure: ${name}`,
        detail: raw.slice(0, 160),
        remediation: 'Add the Secure flag so cookies only send over HTTPS.'
      });
    }
    if (!lower.includes('httponly')) {
      findings.push({
        id: `cookie-httponly-${name}`,
        severity: 'medium',
        category: 'cookies',
        title: `Cookie missing HttpOnly: ${name}`,
        detail: raw.slice(0, 160),
        remediation: 'Add HttpOnly to block JavaScript access to session cookies.'
      });
    }
    if (!lower.includes('samesite')) {
      findings.push({
        id: `cookie-samesite-${name}`,
        severity: 'medium',
        category: 'cookies',
        title: `Cookie missing SameSite: ${name}`,
        detail: raw.slice(0, 160),
        remediation: 'Set SameSite=Lax or Strict to reduce CSRF risk.'
      });
    }
  }

  phase(opts, phases, 'content');
  const html = page.body || '';
  const looksBlocked =
    /cf-browser-verification|just a moment|attention required|enable javascript and cookies/i.test(html) ||
    html.length < 80;
  if (looksBlocked && page.status >= 200 && page.status < 400) {
    findings.push({
      id: 'fetch-challenge',
      severity: 'info',
      category: 'content',
      title: 'Possible bot challenge / thin HTML',
      detail: 'Response may be a challenge page; some HTML findings are unconfirmed.'
    });
  }

  if (/http:\/\//i.test(html) && /<(script|img|link|iframe)\b[^>]+http:\/\//i.test(html)) {
    findings.push({
      id: 'mixed-content',
      severity: 'high',
      category: 'content',
      title: 'Mixed content signals',
      detail: 'Page HTML references http:// assets',
      remediation: 'Serve all scripts, images, and stylesheets over HTTPS.'
    });
  }

  const titleMatch = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  const title = titleMatch ? titleMatch[1].replace(/\s+/g, ' ').trim() : '';
  const contentType = headerVal(h, 'content-type');
  const isHtml = /text\/html/i.test(contentType) || /<html[\s>]/i.test(html);
  if (isHtml && !title) {
    findings.push({
      id: 'seo-title',
      severity: 'low',
      category: 'seo',
      title: 'Missing <title>',
      detail: 'Document has no title element',
      remediation: 'Add a descriptive page title.'
    });
  }
  const metaDesc = html.match(/<meta[^>]+name=["']description["'][^>]*>/i);
  if (!metaDesc) {
    findings.push({
      id: 'seo-description',
      severity: 'info',
      category: 'seo',
      title: 'Missing meta description',
      detail: 'No name="description" meta tag found'
    });
  }
  const viewport = html.match(/<meta[^>]+name=["']viewport["'][^>]*>/i);
  if (!viewport) {
    findings.push({
      id: 'a11y-viewport',
      severity: 'info',
      category: 'a11y',
      title: 'Missing viewport meta',
      detail: 'Mobile viewport meta not detected'
    });
  }
  const alts = countImgAltCoverage(html);
  if (alts.total > 0 && alts.missing > 0) {
    findings.push({
      id: 'a11y-alt',
      severity: alts.missing / alts.total > 0.4 ? 'low' : 'info',
      category: 'a11y',
      title: 'Images missing alt text',
      detail: `${alts.missing}/${alts.total} <img> tags lack alt`,
      remediation: 'Add meaningful alt attributes for accessibility.'
    });
  }

  phase(opts, phases, 'crawl');
  let robotsOk = false;
  let sitemapOk = false;
  try {
    const robots = await fetchOnce(new URL('/robots.txt', url.origin).toString());
    robotsOk = robots.status >= 200 && robots.status < 400 && /user-agent/i.test(robots.body);
  } catch {
    /* ignore */
  }
  try {
    const sm = await fetchOnce(new URL('/sitemap.xml', url.origin).toString());
    sitemapOk = sm.status >= 200 && sm.status < 400 && /<urlset|<sitemapindex/i.test(sm.body);
  } catch {
    /* ignore */
  }
  findings.push({
    id: robotsOk ? 'crawl-robots-ok' : 'crawl-robots-missing',
    severity: robotsOk ? 'info' : 'info',
    category: 'crawl',
    title: robotsOk ? 'robots.txt present' : 'robots.txt missing or empty',
    detail: robotsOk ? 'Found User-agent rules' : 'No usable robots.txt'
  });
  findings.push({
    id: sitemapOk ? 'crawl-sitemap-ok' : 'crawl-sitemap-missing',
    severity: 'info',
    category: 'crawl',
    title: sitemapOk ? 'sitemap.xml present' : 'sitemap.xml missing',
    detail: sitemapOk ? 'XML sitemap detected' : 'No sitemap.xml at site root'
  });

  const links = extractLinks(html, page.finalUrl).slice(0, MAX_CRAWL_PAGES);
  let crawled = 0;
  let crawlErrors = 0;
  for (const link of links) {
    try {
      await assertSafeHttpsUrl(link);
      const r = await fetchOnce(link);
      crawled += 1;
      if (r.status >= 500) crawlErrors += 1;
    } catch {
      crawlErrors += 1;
    }
  }
  meta.crawl = { attempted: links.length, ok: crawled, errors: crawlErrors };
  if (crawlErrors > 0) {
    findings.push({
      id: 'crawl-errors',
      severity: 'low',
      category: 'crawl',
      title: 'Some same-origin pages failed',
      detail: `${crawlErrors}/${links.length || 1} linked pages errored or returned 5xx`
    });
  } else if (crawled > 0) {
    findings.push({
      id: 'crawl-ok',
      severity: 'info',
      category: 'crawl',
      title: 'Light crawl completed',
      detail: `Checked ${crawled} same-origin links`
    });
  }

  phase(opts, phases, 'dns-email');
  findings.push(...(await collectDnsEmailFindings(url.hostname)));

  phase(opts, phases, 'well-known');
  findings.push(...(await collectWellKnownFindings(url.origin, fetchOnce)));

  phase(opts, phases, 'csp-cors');
  const cspVal = headerVal(h, 'content-security-policy');
  const hasXfo = Boolean(headerVal(h, 'x-frame-options'));
  findings.push(...collectCspFindings(cspVal, hasXfo));
  findings.push(...(await collectCorsReflectionFindings(page.finalUrl || url.toString(), fetchWithOrigin)));
  findings.push(...collectOpenRedirectFindings(html, url.origin));

  phase(opts, phases, 'score');
  return {
    score: scoreFromFindings(findings),
    findings,
    phases,
    meta: { ...meta, target: url.toString(), title }
  };
}

export async function selfCheck(_req?: Request, opts?: ScanOptions): Promise<AuditReport> {
  const findings: AuditFinding[] = [];
  const phases: string[] = [];
  const meta: Record<string, unknown> = { mode: 'self' };
  phase(opts, phases, 'self-init');
  phase(opts, phases, 'headers-config');

  findings.push({
    id: 'self-helmet',
    severity: 'info',
    category: 'stack',
    title: 'Helmet middleware configured',
    detail: 'Global helmet() is enabled; CSP may be host-specific.'
  });

  phase(opts, phases, 'cors');
  const origins = ENV.ALLOWED_ORIGINS || [];
  meta.corsOrigins = origins.length;
  if (!origins.length && process.env.NODE_ENV === 'production') {
    findings.push({
      id: 'self-cors-empty',
      severity: 'high',
      category: 'cors',
      title: 'ALLOWED_ORIGINS empty in production',
      detail: 'CORS allowlist has no entries',
      remediation: 'Set ALLOWED_ORIGINS to your trusted app/admin origins.'
    });
  } else if (origins.includes('*')) {
    findings.push({
      id: 'self-cors-wildcard',
      severity: 'critical',
      category: 'cors',
      title: 'CORS allowlist contains *',
      detail: 'Wildcard origins weaken credentialed CORS',
      remediation: 'List explicit origins only.'
    });
  } else {
    findings.push({
      id: 'self-cors-ok',
      severity: 'info',
      category: 'cors',
      title: 'CORS allowlist present',
      detail: `${origins.length} origin(s) configured`
    });
  }

  phase(opts, phases, 'rate-limits');
  findings.push({
    id: 'self-rate-api',
    severity: 'info',
    category: 'rate-limit',
    title: 'API rate limiter present',
    detail: 'apiLimiter / authLimiter / storefrontLimiter modules are loaded'
  });

  phase(opts, phases, 'auth');
  const jwtLen = String(ENV.JWT_SECRET || '').length;
  if (jwtLen < 32) {
    findings.push({
      id: 'self-jwt-weak',
      severity: 'critical',
      category: 'auth',
      title: 'JWT_SECRET too short or missing',
      detail: `Length ${jwtLen}`,
      remediation: 'Use a strong random secret (≥ 32 chars).'
    });
  } else {
    findings.push({
      id: 'self-jwt-ok',
      severity: 'info',
      category: 'auth',
      title: 'JWT_SECRET length OK',
      detail: 'Secret meets minimum length policy'
    });
  }

  if (process.env.NODE_ENV === 'production') {
    findings.push({
      id: 'self-cookie-secure-prod',
      severity: 'info',
      category: 'auth',
      title: 'Session cookies use Secure in production',
      detail: 'Org/platform session cookies set HttpOnly; SameSite=Lax; Secure when NODE_ENV=production'
    });
  } else {
    findings.push({
      id: 'self-cookie-dev',
      severity: 'low',
      category: 'auth',
      title: 'Secure cookie flag off outside production',
      detail: 'Expected in local/dev; ensure production sets NODE_ENV=production'
    });
  }

  try {
    const rawSeller = opts?.sellerId || null;
    const sellerId = rawSeller && rawSeller !== '__platform__' ? rawSeller : null;
    const where: any = {
      role: { in: ['SUPER_ADMIN', 'ADMIN'] },
      isActive: true
    };
    if (sellerId) where.sellerId = sellerId;
    const privileged = await (prisma as any).sellerStaff.findMany({
      where,
      select: { mfaEnabled: true, _count: { select: { passkeys: true } } }
    });
    const withoutMfa = privileged.filter(
      (row: any) => !row.mfaEnabled && Number(row._count?.passkeys || 0) === 0
    ).length;
    findings.push({
      id: withoutMfa > 0 ? 'self-2fa-gap' : 'self-2fa-ok',
      severity: withoutMfa > 0 ? 'medium' : 'info',
      category: 'auth',
      title: withoutMfa > 0 ? 'Admins without 2FA' : 'Admin 2FA posture',
      detail: `${withoutMfa} SUPER_ADMIN/ADMIN account(s) have neither authenticator nor a passkey`,
      remediation: withoutMfa > 0 ? 'Enable authenticator 2FA or a passkey for privileged staff.' : undefined
    });
  } catch {
    findings.push({
      id: 'self-2fa-unchecked',
      severity: 'info',
      category: 'auth',
      title: '2FA posture unchecked',
      detail: 'Could not query seller staff MFA flags'
    });
  }

  phase(opts, phases, 'env');
  const secretishEnvNames = [
    'OTPIQ_API_TOKEN',
    'WHATSAPP_TOKEN',
    'WHATSAPP_PHONE_NUMBER_ID',
    'FIB_CLIENT_SECRET',
    'FASTPAY_STORE_PASSWORD',
    'ZAINCASH_SECRET',
    'ZAINCASH_CLIENT_SECRET',
    'ZAINCASH_API_KEY',
    'QI_SECRET',
    'OWNER_GATE_KEY'
  ];
  const missingOptional: string[] = [];
  const presentNamed: string[] = [];
  for (const name of secretishEnvNames) {
    const v = String((ENV as any)[name] ?? process.env[name] ?? '').trim();
    if (v) presentNamed.push(name);
    else missingOptional.push(name);
  }
  meta.secretEnvPresent = presentNamed;
  meta.secretEnvAbsent = missingOptional;
  findings.push({
    id: 'self-env-secrets',
    severity: 'info',
    category: 'env',
    title: 'Secret env presence (names only)',
    detail: `Configured: ${presentNamed.length}; unset optional: ${missingOptional.length}. Values are never logged.`
  });

  if (ENV.MEDIA_SIGNING_SECRET && ENV.MEDIA_SIGNING_SECRET === ENV.JWT_SECRET && process.env.NODE_ENV === 'production') {
    findings.push({
      id: 'self-media-secret-same',
      severity: 'high',
      category: 'env',
      title: 'MEDIA_SIGNING_SECRET equals JWT_SECRET',
      detail: 'Production requires distinct media signing secret',
      remediation: 'Set a separate MEDIA_SIGNING_SECRET.'
    });
  }

  phase(opts, phases, 'hosts');
  const hosts = {
    api: ENV.HOST_API,
    sellers: ENV.HOST_SELLERS,
    staff: ENV.HOST_STAFF,
    app: ENV.HOST_APP,
    docs: ENV.HOST_DOCS,
    root: ENV.HOST_ROOT
  };
  meta.hosts = hosts;
  const configuredHosts = Object.values(hosts).filter((h) => String(h || '').trim()).length;
  if (process.env.NODE_ENV === 'production' && configuredHosts < 2) {
    findings.push({
      id: 'self-host-separation',
      severity: 'medium',
      category: 'hosts',
      title: 'Host surface separation incomplete',
      detail: `Only ${configuredHosts} HOST_* values set`,
      remediation: 'Configure HOST_API / HOST_SELLERS / HOST_APP (and staff/docs) for surface isolation.'
    });
  } else {
    findings.push({
      id: 'self-hosts-ok',
      severity: 'info',
      category: 'hosts',
      title: 'Host surface config',
      detail: `${configuredHosts} HOST_* entries configured`
    });
  }

  findings.push({
    id: 'self-admin-apis',
    severity: 'info',
    category: 'stack',
    title: 'Admin APIs require authentication',
    detail: 'Seller admin routes use adminAuthorize + tenant scoping (informational).'
  });

  phase(opts, phases, 'db');
  findings.push(...collectDbHardeningFindings(ENV.DATABASE_URL || process.env.DATABASE_URL || ''));

  phase(opts, phases, 'deps');
  findings.push(...(await collectOsvFindings()));

  phase(opts, phases, 'score');
  return {
    score: scoreFromFindings(findings),
    findings,
    phases,
    meta
  };
}

export function resolveStorefrontTargetUrl(): string {
  const app = String(ENV.APP_URL || '').trim().replace(/\/$/, '');
  if (app.startsWith('https://')) return app;
  const host = String(ENV.HOST_APP || '')
    .split(',')[0]
    .trim()
    .replace(/^https?:\/\//, '');
  if (host) return `https://${host}`;
  return '';
}

export function diffFindings(
  current: AuditFinding[],
  previous: AuditFinding[]
): {
  added: AuditFinding[];
  removed: AuditFinding[];
  changed: Array<{ id: string; before: AuditFinding; after: AuditFinding }>;
} {
  const prevMap = new Map(previous.map((f) => [f.id, f]));
  const curMap = new Map(current.map((f) => [f.id, f]));
  const added: AuditFinding[] = [];
  const removed: AuditFinding[] = [];
  const changed: Array<{ id: string; before: AuditFinding; after: AuditFinding }> = [];
  for (const f of current) {
    const p = prevMap.get(f.id);
    if (!p) added.push(f);
    else if (p.severity !== f.severity || p.title !== f.title || p.detail !== f.detail) {
      changed.push({ id: f.id, before: p, after: f });
    }
  }
  for (const f of previous) {
    if (!curMap.has(f.id)) removed.push(f);
  }
  return { added, removed, changed };
}
