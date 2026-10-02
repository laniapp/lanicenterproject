import crypto from 'crypto';
import { Request, Response, NextFunction } from 'express';
import rateLimit from 'express-rate-limit';
import path from 'path';
import fs from 'fs';
import { ENV } from '../config/env.js';
import { UPLOADS_ROOT, resolveUploadAbsPath } from './imageStore.js';

const DEFAULT_TTL_SEC = 60 * 60 * 4; // 4 hours

function mediaSecret(): string {
  const secret = ENV.MEDIA_SIGNING_SECRET || ENV.JWT_SECRET;
  if (!secret || secret.length < 16) {
    throw new Error('MEDIA_SIGNING_SECRET or JWT_SECRET must be set (min 16 chars)');
  }
  return secret;
}

/** Normalize to a path like `/uploads/...` (no query, no host). */
export function normalizeUploadPath(raw: string): string | null {
  let s = String(raw || '').trim();
  if (!s) return null;
  // Strip origin if absolute
  try {
    if (/^https?:\/\//i.test(s)) {
      const u = new URL(s);
      s = u.pathname;
    }
  } catch {
    /* keep as-is */
  }
  // Drop query/hash
  s = s.split('?')[0].split('#')[0];
  if (!s.startsWith('/')) s = `/${s}`;
  if (s.startsWith('/admin/uploads/')) s = s.replace(/^\/admin/, '');
  if (!s.startsWith('/uploads/')) return null;
  if (s.includes('..')) return null;
  return s;
}

function signPayload(pathname: string, exp: number): string {
  return crypto.createHmac('sha256', mediaSecret()).update(`${pathname}.${exp}`).digest('hex');
}

export function signMediaPath(rawPath: string, ttlSeconds = DEFAULT_TTL_SEC): string {
  const pathname = normalizeUploadPath(rawPath);
  if (!pathname) return String(rawPath || '');
  const exp = Math.floor(Date.now() / 1000) + Math.max(60, ttlSeconds);
  const sig = signPayload(pathname, exp);
  return `${pathname}?exp=${exp}&sig=${sig}`;
}

/** Absolute signed URL for API responses. */
export function signMediaAbsoluteUrl(rawPath: string, origin?: string, ttlSeconds = DEFAULT_TTL_SEC): string {
  const signed = signMediaPath(rawPath, ttlSeconds);
  if (/^https?:\/\//i.test(signed)) return signed;
  const base = (origin || ENV.APP_URL || '').replace(/\/$/, '');
  if (!base) return signed;
  return `${base}${signed.startsWith('/') ? signed : `/${signed}`}`;
}

export function verifyMediaSignature(pathname: string, expRaw: unknown, sigRaw: unknown): 'ok' | 'missing' | 'expired' | 'invalid' {
  const exp = Number(expRaw);
  const sig = String(sigRaw || '');
  if (!Number.isFinite(exp) || !sig) return 'missing';
  if (exp < Math.floor(Date.now() / 1000)) return 'expired';
  const expected = signPayload(pathname, exp);
  const a = Buffer.from(expected);
  const b = Buffer.from(sig);
  if (a.length !== b.length) return 'invalid';
  if (!crypto.timingSafeEqual(a, b)) return 'invalid';
  return 'ok';
}

export const mediaFailLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 60,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many invalid media requests.' },
  skip: (req) => {
    // Only count failures — applied after verify fails via skipSuccessfulRequests
    return false;
  },
  skipSuccessfulRequests: true
});

/**
 * Serve /uploads/* only when HMAC signature is valid.
 * Mount BEFORE open static handlers; do not use express.static for uploads.
 */

const UPLOADS_ABS_ROOT = UPLOADS_ROOT;
export function signedUploadsMiddleware(req: Request, res: Response, next: NextFunction) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return res.status(405).type('text/plain').send('Method Not Allowed');
  }

  const pathname = normalizeUploadPath(req.path.startsWith('/uploads') ? req.path : `/uploads${req.path}`);
  if (!pathname) return res.status(404).type('text/plain').send('Not Found');

  const status = verifyMediaSignature(pathname, req.query.exp, req.query.sig);
  if (status === 'missing' || status === 'invalid') {
    return res.status(403).type('text/plain').send('Forbidden');
  }
  if (status === 'expired') {
    return res.status(410).type('text/plain').send('Gone');
  }

  const abs = resolveUploadAbsPath(pathname);
  if (!abs || !abs.startsWith(UPLOADS_ABS_ROOT)) {
    return res.status(403).type('text/plain').send('Forbidden');
  }
  if (!fs.existsSync(abs) || !fs.statSync(abs).isFile()) {
    return res.status(404).type('text/plain').send('Not Found');
  }

  res.setHeader('Cache-Control', 'private, max-age=300');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
  return res.sendFile(abs);
}

