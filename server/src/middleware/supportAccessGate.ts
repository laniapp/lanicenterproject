/**
 * Staff desk gate on support.* — no public links, no Cloudflare Access / IOA branding.
 *
 * Flow:
 * 1. Staff open a generated invite URL `/go/<token>` (or emergency SUPPORT_DESK_ENTRY_PATH) → httpOnly cookie.
 * 2. /app*, /auth*, /support-agent* require that cookie (or VPN CIDR allowlist when set).
 * 3. Without gate → plain 404 (looks like the page does not exist).
 *
 * Later: put your own VPN in front and optionally set SUPPORT_DESK_CIDRS to VPN egress IPs.
 */
import type { Request, Response, NextFunction } from 'express';
import crypto from 'crypto';
import { ENV } from '../config/env.js';
import { isSupportPublicHost } from './supportChatProxy.js';
import { clientIp } from '../utils/ipLookup.js';
import { redeemSupportDeskInvite } from '../modules/supportDeskInvites.js';

const COOKIE = 'lani_desk_gate';
const COOKIE_CAP_MS = 7 * 24 * 60 * 60 * 1000;
const PROTECTED_PREFIXES = [
  '/app',
  '/auth',
  '/super_admin',
  '/support-agent',
  '/api/v1/accounts',
  '/api/v1/profile',
  '/platform/api',
  '/vite',
  '/packs'
];

function entryPath(): string {
  const raw = String(ENV.SUPPORT_DESK_ENTRY_PATH || '').trim();
  if (!raw) return '';
  return raw.startsWith('/') ? raw : `/${raw}`;
}

function cookieSecret(): string {
  return (
    String(ENV.SUPPORT_DESK_COOKIE_SECRET || '').trim() ||
    String(ENV.SUPPORT_GATEWAY_SECRET || '').trim() ||
    'lani-desk-dev'
  );
}

/** Cookie value: issued.expMs.sig — expMs is absolute expiry (capped 7d from issue). */
function signGate(expiresAtMs: number): string {
  const now = Date.now();
  const exp = Math.min(expiresAtMs, now + COOKIE_CAP_MS);
  const ts = now.toString(36);
  const expPart = Math.floor(exp).toString(36);
  const sig = crypto
    .createHmac('sha256', cookieSecret())
    .update(`desk:${ts}:${expPart}`)
    .digest('hex')
    .slice(0, 32);
  return `${ts}.${expPart}.${sig}`;
}

function validGate(token: string): boolean {
  const parts = String(token || '').split('.');
  // New format: issued.exp.sig
  if (parts.length === 3) {
    const [ts, expPart, sig] = parts;
    if (!ts || !expPart || !sig) return false;
    const expect = crypto
      .createHmac('sha256', cookieSecret())
      .update(`desk:${ts}:${expPart}`)
      .digest('hex')
      .slice(0, 32);
    if (sig !== expect) return false;
    const exp = parseInt(expPart, 36);
    if (!Number.isFinite(exp)) return false;
    return Date.now() < exp;
  }
  // Legacy break-glass cookies: issued.sig (30d)
  if (parts.length === 2) {
    const [ts, sig] = parts;
    if (!ts || !sig) return false;
    const expect = crypto
      .createHmac('sha256', cookieSecret())
      .update(`desk:${ts}`)
      .digest('hex')
      .slice(0, 32);
    if (sig !== expect) return false;
    const issued = parseInt(ts, 36);
    if (!Number.isFinite(issued)) return false;
    return Date.now() - issued < 30 * 24 * 60 * 60 * 1000;
  }
  return false;
}

function readCookie(req: Request, name: string): string {
  const raw = String(req.headers.cookie || '');
  const m = raw.match(new RegExp(`(?:^|;\\s*)${name}=([^;]+)`));
  return m ? decodeURIComponent(m[1]) : '';
}

function parseCidrs(): string[] {
  return String(ENV.SUPPORT_DESK_CIDRS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
}

/** Very small CIDR / exact IP check (IPv4). */
function ipAllowed(ip: string): boolean {
  const list = parseCidrs();
  if (!list.length) return false;
  const clean = ip.replace(/^::ffff:/, '');
  for (const rule of list) {
    if (rule === clean) return true;
    if (!rule.includes('/')) continue;
    const [net, bitsStr] = rule.split('/');
    const bits = Number(bitsStr);
    if (!net || !Number.isFinite(bits)) continue;
    const ipNum = ipv4ToInt(clean);
    const netNum = ipv4ToInt(net);
    if (ipNum === null || netNum === null) continue;
    const mask = bits === 0 ? 0 : (~0 << (32 - bits)) >>> 0;
    if ((ipNum & mask) === (netNum & mask)) return true;
  }
  return false;
}

function ipv4ToInt(ip: string): number | null {
  const p = ip.split('.').map((x) => Number(x));
  if (p.length !== 4 || p.some((n) => !Number.isFinite(n) || n < 0 || n > 255)) return null;
  return ((p[0] << 24) | (p[1] << 16) | (p[2] << 8) | p[3]) >>> 0;
}

export function isSupportProtectedPath(path: string): boolean {
  const p = path || '/';
  return PROTECTED_PREFIXES.some((pre) => p === pre || p.startsWith(`${pre}/`));
}

export function isSupportPublicPortalPath(path: string): boolean {
  const p = path || '/';
  const entry = entryPath();
  if (entry && (p === entry || p.startsWith(`${entry}/`))) return true;
  // Dynamic invite tokens (handler consumes them in the gate)
  if (/^\/go\/[a-f0-9]{32,96}\/?$/i.test(p)) return true;
  if (p === '/' || p === '' || p === '/index.html') return true;
  if (p === '/help' || p.startsWith('/help/')) return true;
  if (p.startsWith('/support-site/')) return true;
  if (p.startsWith('/brand/') || p.startsWith('/css/') || p.startsWith('/js/')) return true;
  if (p === '/favicon.png' || p === '/logo.png') return true;
  if (p.startsWith('/api/support/')) return true;
  if (p.startsWith('/api/v1/widget')) return true;
  if (p === '/widget' || p.startsWith('/widget/')) return true;
  if (p.startsWith('/cable')) return true;
  return false;
}

function deny404(res: Response) {
  res.status(404).type('text/plain').send('Not Found');
}

function setDeskCookie(res: Response, expiresAtMs: number) {
  const value = signGate(expiresAtMs);
  const maxAge = Math.max(60, Math.floor((expiresAtMs - Date.now()) / 1000));
  res.setHeader(
    'Set-Cookie',
    `${COOKIE}=${encodeURIComponent(value)}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=${maxAge}`
  );
}

function hasDeskAccess(req: Request): boolean {
  const ip = clientIp(req) || req.ip || '';
  if (ip && ipAllowed(ip)) return true;
  const token = readCookie(req, COOKIE);
  return validGate(token);
}

/**
 * Secret entry + cookie gate for staff desk paths.
 */
export function supportAccessGate(req: Request, res: Response, next: NextFunction) {
  if (!isSupportPublicHost(req.headers.host || req.hostname)) return next();
  const path = req.path || '/';
  const entry = entryPath();

  // Emergency break-glass env path (optional)
  if (entry && (path === entry || path === `${entry}/`)) {
    setDeskCookie(res, Date.now() + COOKIE_CAP_MS);
    return res.redirect(302, '/app');
  }

  // Generated invite: /go/<hex token>
  const inviteMatch = path.match(/^\/go\/([a-f0-9]{32,96})\/?$/i);
  if (inviteMatch) {
    redeemSupportDeskInvite(inviteMatch[1])
      .then((redeemed) => {
        if (!redeemed) return deny404(res);
        setDeskCookie(res, redeemed.expiresAt.getTime());
        return res.redirect(302, '/app');
      })
      .catch(() => deny404(res));
    return;
  }

  if (isSupportPublicPortalPath(path) && !isSupportProtectedPath(path)) return next();
  if (!isSupportProtectedPath(path)) return next();

  // Desk assets/API — require secret cookie or VPN CIDR
  if (hasDeskAccess(req)) return next();
  return deny404(res);
}
