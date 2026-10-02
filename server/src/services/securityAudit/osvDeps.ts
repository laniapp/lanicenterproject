import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import type { AuditFinding } from '../securityAuditService.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const CACHE_PATH = path.join(__dirname, '../../../.cache/osv-deps.json');
const CACHE_TTL_MS = 24 * 60 * 60 * 1000;

type LockPkg = { name: string; version: string };

function readLockPackages(): LockPkg[] {
  const lockPath = path.join(__dirname, '../../../package-lock.json');
  if (!fs.existsSync(lockPath)) return [];
  const raw = JSON.parse(fs.readFileSync(lockPath, 'utf8'));
  const out: LockPkg[] = [];
  const packages = raw.packages || {};
  for (const [key, meta] of Object.entries(packages) as Array<[string, any]>) {
    if (!key || key === '') continue;
    const name = String(meta.name || key.replace(/^node_modules\//, '')).trim();
    const version = String(meta.version || '').trim();
    if (!name || !version || name.includes('node_modules/')) continue;
    // top-level deps only to keep OSV batch small
    if (!key.startsWith('node_modules/') || key.slice('node_modules/'.length).includes('/')) continue;
    out.push({ name, version });
  }
  // unique
  const seen = new Set<string>();
  return out.filter((p) => {
    const k = `${p.name}@${p.version}`;
    if (seen.has(k)) return false;
    seen.add(k);
    return true;
  });
}

function severityFromOsv(vuln: any): 'critical' | 'high' | 'medium' | 'low' {
  const sev = String(vuln?.database_specific?.severity || vuln?.severity?.[0]?.type || '').toUpperCase();
  if (sev.includes('CRITICAL')) return 'critical';
  if (sev.includes('HIGH')) return 'high';
  if (sev.includes('MODERATE') || sev.includes('MEDIUM')) return 'medium';
  const score = Number(vuln?.severity?.[0]?.score || 0);
  if (score >= 9) return 'critical';
  if (score >= 7) return 'high';
  if (score >= 4) return 'medium';
  return 'low';
}

export async function collectOsvFindings(): Promise<AuditFinding[]> {
  const findings: AuditFinding[] = [];
  try {
    if (fs.existsSync(CACHE_PATH)) {
      const cached = JSON.parse(fs.readFileSync(CACHE_PATH, 'utf8'));
      if (cached?.at && Date.now() - cached.at < CACHE_TTL_MS && Array.isArray(cached.findings)) {
        return cached.findings as AuditFinding[];
      }
    }
  } catch {
    /* rebuild */
  }

  const pkgs = readLockPackages().slice(0, 80);
  if (!pkgs.length) {
    return [
      {
        id: 'osv-no-lock',
        severity: 'info',
        category: 'deps',
        title: 'No package-lock packages to scan',
        detail: 'package-lock.json missing or empty'
      }
    ];
  }

  try {
    const queries = pkgs.map((p) => ({
      package: { name: p.name, ecosystem: 'npm' },
      version: p.version
    }));
    const res = await fetch('https://api.osv.dev/v1/querybatch', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ queries })
    });
    if (!res.ok) {
      findings.push({
        id: 'osv-query-failed',
        severity: 'info',
        category: 'deps',
        title: 'OSV query failed',
        detail: `HTTP ${res.status}`
      });
      return findings;
    }
    const data: any = await res.json();
    const results = Array.isArray(data?.results) ? data.results : [];
    let hitCount = 0;
    results.forEach((r: any, i: number) => {
      const vulns = Array.isArray(r?.vulns) ? r.vulns : [];
      if (!vulns.length) return;
      const pkg = pkgs[i];
      for (const v of vulns.slice(0, 2)) {
        hitCount += 1;
        const sev = severityFromOsv(v);
        findings.push({
          id: `osv-${pkg.name}-${v.id || hitCount}`,
          severity: sev,
          category: 'deps',
          title: `Vulnerable dependency: ${pkg.name}@${pkg.version}`,
          detail: `${v.id || 'OSV'}: ${String(v.summary || '').slice(0, 140)}`,
          remediation: 'Update the package or apply a patched release.'
        });
      }
    });
    if (!hitCount) {
      findings.push({
        id: 'osv-clean',
        severity: 'info',
        category: 'deps',
        title: 'No OSV vulns for scanned lockfile deps',
        detail: `Checked ${pkgs.length} top-level packages`
      });
    } else {
      findings.push({
        id: 'osv-summary',
        severity: 'info',
        category: 'deps',
        title: 'OSV dependency scan complete',
        detail: `${hitCount} vulnerability hits across ${pkgs.length} packages`
      });
    }

    try {
      fs.mkdirSync(path.dirname(CACHE_PATH), { recursive: true });
      fs.writeFileSync(CACHE_PATH, JSON.stringify({ at: Date.now(), findings }), 'utf8');
    } catch {
      /* ignore cache write */
    }
  } catch (err: any) {
    findings.push({
      id: 'osv-error',
      severity: 'info',
      category: 'deps',
      title: 'OSV scan error',
      detail: err?.message || 'fetch failed'
    });
  }

  return findings;
}

export function collectDbHardeningFindings(databaseUrl: string): AuditFinding[] {
  const findings: AuditFinding[] = [];
  const raw = String(databaseUrl || '').trim();
  if (!raw) {
    findings.push({
      id: 'db-url-missing',
      severity: 'high',
      category: 'db',
      title: 'DATABASE_URL missing',
      detail: 'No database URL configured'
    });
    return findings;
  }
  let u: URL | null = null;
  try {
    u = new URL(raw);
  } catch {
    findings.push({
      id: 'db-url-parse',
      severity: 'medium',
      category: 'db',
      title: 'DATABASE_URL could not be parsed',
      detail: 'Unable to inspect SSL settings'
    });
    return findings;
  }
  const sslmode = (u.searchParams.get('sslmode') || '').toLowerCase();
  const host = u.hostname;
  const isLocal = host === 'localhost' || host === '127.0.0.1';
  if (process.env.NODE_ENV === 'production' && !isLocal) {
    if (!sslmode || sslmode === 'disable' || sslmode === 'allow' || sslmode === 'prefer') {
      findings.push({
        id: 'db-ssl-weak',
        severity: 'high',
        category: 'db',
        title: 'Database SSL not required in production',
        detail: `sslmode=${sslmode || '(unset)'} host=${host}`,
        remediation: 'Use sslmode=require (or verify-full) for production Postgres.'
      });
    } else {
      findings.push({
        id: 'db-ssl-ok',
        severity: 'info',
        category: 'db',
        title: 'Database SSL mode set',
        detail: `sslmode=${sslmode}`
      });
    }
  } else {
    findings.push({
      id: 'db-ssl-dev',
      severity: 'info',
      category: 'db',
      title: 'DB SSL check skipped/local',
      detail: isLocal ? 'Local database host' : `NODE_ENV=${process.env.NODE_ENV || 'unset'}`
    });
  }
  return findings;
}
