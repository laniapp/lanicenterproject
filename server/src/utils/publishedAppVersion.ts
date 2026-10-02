// File: server/src/utils/publishedAppVersion.ts
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const BUYER_VERSION_FILE = path.join(
  __dirname,
  '../../public/site/releases/app-version.json'
);
const SELLER_VERSION_FILE = path.join(
  __dirname,
  '../../public/seller/releases/apk-version.json'
);
const ADMIN_VERSION_FILE = path.join(
  __dirname,
  '../../public/staff/releases/apk-version.json'
);
const BUYER_DESKTOP_FILE = path.join(
  __dirname,
  '../../public/site/releases/desktop-version.json'
);
const SELLER_DESKTOP_FILE = path.join(
  __dirname,
  '../../public/seller/releases/desktop-version.json'
);
const ADMIN_DESKTOP_FILE = path.join(
  __dirname,
  '../../public/staff/releases/desktop-version.json'
);

export type PublishedAppVersion = {
  version: string;
  forceUpdate: boolean;
  publishedAt?: string;
  file?: string;
  downloadName?: string;
};

export type PublishedDesktopVersion = {
  version: string;
  forceUpdate: boolean;
  publishedAt?: string;
  windowsFile?: string;
  linuxFile?: string;
};

function readJsonFile(filePath: string): any | null {
  try {
    if (!fs.existsSync(filePath)) return null;
    const text = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '');
    return JSON.parse(text);
  } catch {
    return null;
  }
}

function readVersionFile(filePath: string): PublishedAppVersion | null {
  const raw = readJsonFile(filePath);
  if (!raw) return null;
  const version = String(raw?.version || '').trim();
  if (!version) return null;
  return {
    version,
    forceUpdate: raw?.forceUpdate === true,
    publishedAt: raw?.publishedAt ? String(raw.publishedAt) : undefined,
    file: raw?.file ? String(raw.file) : undefined,
    downloadName: raw?.downloadName ? String(raw.downloadName) : undefined
  };
}

function readDesktopVersionFile(filePath: string): PublishedDesktopVersion | null {
  const raw = readJsonFile(filePath);
  if (!raw) return null;
  const version = String(raw?.version || '').trim();
  if (!version) return null;
  return {
    version,
    forceUpdate: raw?.forceUpdate === true,
    publishedAt: raw?.publishedAt ? String(raw.publishedAt) : undefined,
    windowsFile: raw?.windowsFile ? String(raw.windowsFile) : undefined,
    linuxFile: raw?.linuxFile ? String(raw.linuxFile) : undefined
  };
}

/** Latest buyer APK published via lanicenter/scripts/publish-apk.sh */
export function readPublishedAppVersion(): PublishedAppVersion | null {
  return readVersionFile(BUYER_VERSION_FILE);
}

/** Latest supplier APK published via lanicenter_supplier/scripts/publish-apk.sh */
export function readPublishedSellerAppVersion(): PublishedAppVersion | null {
  return readVersionFile(SELLER_VERSION_FILE);
}

/** Latest platform-ops APK published via lanicenter_admin/scripts/publish-apk.sh */
export function readPublishedAdminAppVersion(): PublishedAppVersion | null {
  return readVersionFile(ADMIN_VERSION_FILE);
}

export function readPublishedBuyerDesktopVersion(): PublishedDesktopVersion | null {
  return readDesktopVersionFile(BUYER_DESKTOP_FILE);
}

export function readPublishedSellerDesktopVersion(): PublishedDesktopVersion | null {
  return readDesktopVersionFile(SELLER_DESKTOP_FILE);
}

export function readPublishedAdminDesktopVersion(): PublishedDesktopVersion | null {
  return readDesktopVersionFile(ADMIN_DESKTOP_FILE);
}

export function compareAppVersions(a: string, b: string): number {
  const parts = (v: string) =>
    String(v)
      .trim()
      .replace(/[^0-9.+]/g, '')
      .split(/[.+]/)
      .filter(Boolean)
      .map((x) => Number.parseInt(x, 10) || 0);
  const pa = parts(a);
  const pb = parts(b);
  const n = Math.max(pa.length, pb.length);
  for (let i = 0; i < n; i++) {
    const av = pa[i] ?? 0;
    const bv = pb[i] ?? 0;
    if (av !== bv) return av < bv ? -1 : 1;
  }
  return 0;
}

export function maxAppVersion(...versions: Array<string | null | undefined>): string | null {
  let best: string | null = null;
  for (const v of versions) {
    const t = String(v || '').trim();
    if (!t) continue;
    if (!best || compareAppVersions(t, best) > 0) best = t;
  }
  return best;
}

function publicHttpsOrigin(raw: string): string {
  const host = String(raw || '')
    .split(',')[0]
    .trim()
    .replace(/^https?:\/\//i, '')
    .replace(/\/$/, '');
  if (!host) return '';
  return `https://${host}`;
}

export function buyerPublicOrigin(): string {
  return publicHttpsOrigin(process.env.HOST_APP || process.env.APP_URL || 'lanicenter.com');
}

/**
 * Canonical public installer host — binaries + SSO redeem live only here.
 * Override with PUBLIC_DOWNLOAD_ORIGIN if needed; never fall back to store/ops hosts.
 */
export function downloadPublicOrigin(): string {
  const override = String(process.env.PUBLIC_DOWNLOAD_ORIGIN || '').trim();
  if (override) {
    try {
      return new URL(override).origin;
    } catch {
      return publicHttpsOrigin(override);
    }
  }
  return publicHttpsOrigin(
    process.env.HOST_DOWNLOAD || 'download.lanicenter.com'
  );
}

/** Legacy supplier host (SSO / updater aliases only — no public binaries). */
export function sellerPublicOrigin(): string {
  return publicHttpsOrigin(
    process.env.HOST_SELLERS || 'supplier.lanicenter.com'
  );
}

/** Legacy admin host (SSO / updater aliases only — no public binaries). */
export function staffPublicOrigin(): string {
  return publicHttpsOrigin(process.env.HOST_STAFF || 'admin.lanicenter.com');
}

/** Reject localhost / LAN / non-HTTPS public download URLs. */
export function sanitizePublicHttpsUrl(url: string | null | undefined): string | null {
  const raw = String(url || '').trim();
  if (!raw) return null;
  let u: URL;
  try {
    u = new URL(raw);
  } catch {
    return null;
  }
  if (u.protocol !== 'https:') return null;
  const host = u.hostname.toLowerCase();
  if (
    host === 'localhost' ||
    host.endsWith('.localhost') ||
    host === '127.0.0.1' ||
    host === '::1' ||
    host === '0.0.0.0' ||
    host.startsWith('10.') ||
    host.startsWith('192.168.') ||
    /^172\.(1[6-9]|2\d|3[0-1])\./.test(host)
  ) {
    return null;
  }
  return u.toString().replace(/\/$/, '');
}

export function joinPublicDownload(origin: string, pathSuffix: string): string | null {
  const base = sanitizePublicHttpsUrl(origin);
  if (!base) return null;
  const suffix = String(pathSuffix || '').replace(/^\//, '');
  if (!suffix) return base;
  return sanitizePublicHttpsUrl(`${base}/${suffix}`);
}
