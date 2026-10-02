import type { Request, Response, NextFunction } from 'express';
import { listHosts, resolveHostRole } from './hostSurface.js';
import { ENV } from '../config/env.js';
import { readOrgSecuritySession, verifySessionCsrf, orgSessionCookieName } from './sessionCookies.js';
import { isSellerFlutterClient } from './sellerClientAuth.js';

const SAFE_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);

const normalizeHost = (raw: string) =>
  String(raw || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');

const requestHost = (req: Request) =>
  normalizeHost(String(req.headers['x-forwarded-host'] || req.headers.host || req.hostname || ''));

const originHost = (req: Request) => {
  const origin = String(req.headers.origin || '').trim();
  if (origin) {
    try {
      return normalizeHost(new URL(origin).host);
    } catch {
      return '';
    }
  }
  const referer = String(req.headers.referer || '').trim();
  if (referer) {
    try {
      return normalizeHost(new URL(referer).host);
    } catch {
      return '';
    }
  }
  return '';
};

const allowedSellerHosts = () => {
  const hosts = new Set(listHosts(ENV.HOST_SELLERS));
  hosts.add('localhost');
  hosts.add('127.0.0.1');
  return hosts;
};

/** CSRF exempt only for true Flutter Bearer — never for browser spoofed X-Client. */
const isFlutterBearerOnly = (req: Request) => {
  if (!isSellerFlutterClient(req)) return false;
  const auth = String(req.headers.authorization || '');
  if (!/^Bearer\s+\S+/i.test(auth)) return false;
  const cookie = String(req.headers.cookie || '');
  const name = orgSessionCookieName();
  if (cookie.includes(`${name}=`)) return false;
  return true;
};

const isWebhookPath = (path: string) =>
  (path.startsWith('/api/payments/') &&
    (path.includes('/webhook') || path.includes('/ipn') || path.includes('/callback'))) ||
  path === '/api/webhooks/inbound-email';

/**
 * CSRF + Origin enforcement for seller cookie-authenticated mutations.
 * Flutter Bearer-only clients and payment webhooks are exempt.
 */
export async function requireSellerCsrf(req: Request, res: Response, next: NextFunction) {
  if (SAFE_METHODS.has(String(req.method || 'GET').toUpperCase())) return next();
  if (isWebhookPath(req.path || '')) return next();
  if (isFlutterBearerOnly(req)) return next();

  const role = resolveHostRole(requestHost(req));
  // Only gate sellers host + cookie session paths. Staff/platform keep their own auth.
  if (role !== 'sellers' && role !== 'any') return next();

  const sess = await readOrgSecuritySession(req);
  if (!sess) return next(); // unauthenticated mutations fail later in adminAuthorize

  const host = requestHost(req);
  const from = originHost(req);
  const allowed = allowedSellerHosts();
  if (from && !allowed.has(from) && from !== host) {
    return res.status(403).json({ error: 'Invalid request origin.', errorKey: 'err_csrf_origin' });
  }
  // Require Origin/Referer on sellers host for mutations when cookies are used.
  if (role === 'sellers' && !from && process.env.NODE_ENV === 'production') {
    return res.status(403).json({ error: 'Missing request origin.', errorKey: 'err_csrf_origin' });
  }

  const token = String(req.headers['x-csrf-token'] || req.headers['x-xsrf-token'] || '').trim();
  if (!verifySessionCsrf(sess.row.csrfSecretHash, token)) {
    return res.status(403).json({ error: 'Invalid CSRF token.', errorKey: 'err_csrf_token' });
  }
  return next();
}

/** Return CSRF secret for the current live session (raw secret is only available at set time).
 * Clients receive a rotated token via login/bootstrap endpoints that store the raw secret
 * hashed in DB — bootstrap returns a fresh token by rotating csrfSecretHash when needed.
 */
export async function issueCsrfForSession(req: Request, res: Response) {
  const sess = await readOrgSecuritySession(req);
  if (!sess) return res.status(401).json({ error: 'Unauthorized' });
  // Rotate CSRF secret so bootstrap can return a usable raw token.
  const { randomToken, sha256 } = await import('../services/sellerSecurityService.js');
  const csrfSecret = randomToken(32);
  const { prisma } = await import('../db.js');
  await (prisma as any).sellerSecuritySession.update({
    where: { id: sess.row.id },
    data: { csrfSecretHash: sha256(csrfSecret) }
  });
  res.setHeader('Cache-Control', 'no-store');
  return res.json({ csrfToken: csrfSecret });
}
