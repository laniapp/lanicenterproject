import crypto from 'crypto';
import { Request, Response } from 'express';
import {
  createSecuritySession,
  findLiveSessionByRawId,
  revokeSessionByRawId,
  sha256,
  touchSession
} from '../services/sellerSecurityService.js';
import { SESSION_COOKIE_SEC, SESSION_IDLE_MS } from '../config/sessionTtl.js';

/** Pre-Lani cookie name — cleared on login/logout; never accepted as session. */
export const ORG_SESS_COOKIE_LEGACY = 'sana_sess';
/** Pre-Lani platform cookie — cleared when setting the modern cookie. */
export const PLATFORM_SESS_COOKIE_LEGACY = 'sana_plat_sess';
export const PLATFORM_SESS_COOKIE = 'lani_plat_sess';

/** Production uses __Host- prefix (Secure + Path=/ + no Domain). Dev uses plain name. */
export const orgSessionCookieName = () =>
  process.env.NODE_ENV === 'production' ? '__Host-lani_sess' : 'lani_sess';

const secret = () => process.env.JWT_SECRET || 'lani-session-secret';

const sign = (payload: string) =>
  crypto.createHmac('sha256', secret()).update(payload).digest('base64url');

const parseCookie = (req: Request, name: string) => {
  const fromLib = (req as any).cookies?.[name];
  if (fromLib) return String(fromLib);
  const raw = String(req.headers.cookie || '');
  const match = raw.match(new RegExp(`(?:^|;\\s*)${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}=([^;]+)`));
  return match?.[1] ? decodeURIComponent(match[1]) : '';
};

const packPlatform = (userId: string, role: string, pwdStamp = '') => {
  const exp = Date.now() + SESSION_IDLE_MS;
  const body = Buffer.from(JSON.stringify({ u: userId, r: role, e: exp, p: pwdStamp || undefined })).toString('base64url');
  return `${body}.${sign(body)}`;
};

const unpackPlatform = (raw: string) => {
  const [body, sig] = String(raw || '').split('.');
  if (!body || !sig || sig !== sign(body)) return null;
  try {
    const data = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
    if (!data?.u || !data?.e || Number(data.e) < Date.now()) return null;
    return data as { u: string; r: string; e: number; p?: string };
  } catch {
    return null;
  }
};

/** Fingerprint of password hash — changes on password reset and invalidates old sessions. */
export const passwordSessionStamp = (passwordHash: string) =>
  crypto.createHash('sha256').update(String(passwordHash || '')).digest('base64url').slice(0, 16);

const isHttpsRequest = (req?: Request) => {
  if (process.env.NODE_ENV === 'production') return true;
  if (!req) return false;
  const proto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim().toLowerCase();
  return proto === 'https' || Boolean((req as any).secure);
};

const cookieFlags = (path: string, maxAge: number, req?: Request, hostOnly = false) => {
  const secure = isHttpsRequest(req) || process.env.NODE_ENV === 'production' ? '; Secure' : '';
  // __Host- cookies must be Secure + Path=/ + no Domain.
  const hostBits = hostOnly ? '' : '';
  return `Path=${path}; HttpOnly; SameSite=Lax; Max-Age=${maxAge}${secure}${hostBits}`;
};

export type CreatedOrgSession = {
  sessionId: string;
  csrfSecret: string | null;
  sessionRowId: string;
};

export const setOrgSessionCookie = async (
  res: Response,
  user: { id: string; role: string; sellerId?: string | null; passwordHash?: string | null },
  opts: {
    req?: Request;
    deviceIdHash?: string | null;
    deviceLabel?: string | null;
    ipAddress?: string | null;
    userAgent?: string | null;
    mfaVerifiedAt?: Date | null;
    deviceVerifiedAt?: Date | null;
    withCsrf?: boolean;
  } = {}
): Promise<CreatedOrgSession> => {
  const created = await createSecuritySession({
    sellerStaffId: user.id,
    sellerId: user.sellerId || null,
    deviceIdHash: opts.deviceIdHash || null,
    deviceLabel: opts.deviceLabel || null,
    ipAddress: opts.ipAddress || null,
    userAgent: opts.userAgent || null,
    mfaVerifiedAt: opts.mfaVerifiedAt || null,
    deviceVerifiedAt: opts.deviceVerifiedAt || null,
    withCsrf: opts.withCsrf !== false
  });
  const name = orgSessionCookieName();
  const maxAge = SESSION_COOKIE_SEC;
  res.append('Set-Cookie', `${name}=${encodeURIComponent(created.sessionId)}; ${cookieFlags('/', maxAge, opts.req, true)}`);
  // Clear legacy cookie if present.
  res.append('Set-Cookie', `${ORG_SESS_COOKIE_LEGACY}=; ${cookieFlags('/', 0, opts.req)}`);
  // Stash for response handlers (CSRF bootstrap).
  (res as any).locals = (res as any).locals || {};
  (res as any).locals.orgSessionId = created.sessionId;
  (res as any).locals.orgCsrfSecret = created.csrfSecret;
  (res as any).locals.orgSessionRowId = created.row.id;
  return {
    sessionId: created.sessionId,
    csrfSecret: created.csrfSecret,
    sessionRowId: created.row.id
  };
};

export const clearOrgSessionCookie = async (res: Response, req?: Request, sessionId?: string) => {
  if (sessionId) await revokeSessionByRawId(sessionId, 'logout');
  const name = orgSessionCookieName();
  res.append('Set-Cookie', `${name}=; ${cookieFlags('/', 0, req, true)}`);
  res.append('Set-Cookie', `${ORG_SESS_COOKIE_LEGACY}=; ${cookieFlags('/', 0, req)}`);
};

export const readOrgSessionRawId = (req: Request) => {
  // Modern cookie only — never treat pre-Lani HMAC packs as a session id.
  return parseCookie(req, orgSessionCookieName());
};

/** Live DB-backed session, or null. Touches idle timer throttled. */
export const readOrgSecuritySession = async (req: Request) => {
  const raw = readOrgSessionRawId(req);
  if (!raw) return null;
  const row = await findLiveSessionByRawId(raw);
  if (!row) return null;
  const last = new Date(row.lastSeenAt).getTime();
  if (Date.now() - last > 5 * 60 * 1000) {
    await touchSession(row.id);
  }
  return { rawId: raw, row };
};

/** Compatibility shim used by hostSurface / older callers expecting {u,r,e,p}. */
export const readOrgSession = (req: Request) => {
  // Sync unpack of legacy cookie only (modern sessions are async via readOrgSecuritySession).
  const legacy = parseCookie(req, ORG_SESS_COOKIE_LEGACY);
  if (!legacy) return null;
  // Legacy HMAC packs looked like body.sig — try unpack for migration window.
  const [body, sig] = String(legacy || '').split('.');
  if (!body || !sig || sig !== sign(body)) return null;
  try {
    const data = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
    if (!data?.u || !data?.e || Number(data.e) < Date.now()) return null;
    return data as { u: string; r: string; e: number; p?: string };
  } catch {
    return null;
  }
};

export const setPlatformSessionCookie = (res: Response, user: { id: string; role: string }, req?: Request) => {
  res.append(
    'Set-Cookie',
    `${PLATFORM_SESS_COOKIE}=${packPlatform(user.id, user.role)}; ${cookieFlags('/', SESSION_COOKIE_SEC, req)}`
  );
  res.append('Set-Cookie', `${PLATFORM_SESS_COOKIE_LEGACY}=; ${cookieFlags('/', 0, req)}`);
};

export const clearPlatformSessionCookie = (res: Response, req?: Request) => {
  res.append('Set-Cookie', `${PLATFORM_SESS_COOKIE}=; ${cookieFlags('/', 0, req)}`);
  res.append('Set-Cookie', `${PLATFORM_SESS_COOKIE_LEGACY}=; ${cookieFlags('/', 0, req)}`);
};

export const readPlatformSession = (req: Request) =>
  unpackPlatform(parseCookie(req, PLATFORM_SESS_COOKIE))
  || unpackPlatform(parseCookie(req, PLATFORM_SESS_COOKIE_LEGACY));

export const verifySessionCsrf = (sessionCsrfHash: string | null | undefined, presented: string) => {
  if (!sessionCsrfHash || !presented) return false;
  return sha256(presented) === sessionCsrfHash;
};

// Re-export legacy name for gradual migration.
export const ORG_SESS_COOKIE = ORG_SESS_COOKIE_LEGACY;
