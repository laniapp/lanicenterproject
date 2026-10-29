import crypto from 'crypto';
import fs from 'fs/promises';
import path from 'path';
import { PATHS } from '../config/paths.js';
import { ENV } from '../config/env.js';
import { sanitizeSellerId } from './imageStore.js';

export const KYC_MAX_BYTES = 5 * 1024 * 1024;
export const KYC_SIGNED_TTL_SEC = 10 * 60; // 10 minutes
export const KYC_ALLOWED_MIME = new Set(['image/jpeg', 'image/png', 'image/webp']);

const KYC_ROOT = path.join(PATHS.DATA_ROOT, 'kyc');

function mediaSecret(): string {
  const secret = ENV.MEDIA_SIGNING_SECRET || ENV.JWT_SECRET;
  if (!secret || secret.length < 16) {
    throw new Error('MEDIA_SIGNING_SECRET or JWT_SECRET must be set');
  }
  return secret;
}

export function kycAbsPath(storageKey: string): string | null {
  const key = String(storageKey || '').replace(/\\/g, '/').replace(/^\/+/, '');
  if (!key.startsWith('kyc/') || key.includes('..')) return null;
  const abs = path.resolve(PATHS.DATA_ROOT, key);
  const root = path.resolve(KYC_ROOT);
  if (!abs.startsWith(root + path.sep) && abs !== root) return null;
  return abs;
}

export function detectKycMime(buf: Buffer): string | null {
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return 'image/jpeg';
  }
  if (
    buf.length >= 8 &&
    buf[0] === 0x89 &&
    buf[1] === 0x50 &&
    buf[2] === 0x4e &&
    buf[3] === 0x47
  ) {
    return 'image/png';
  }
  if (
    buf.length >= 12 &&
    buf.toString('ascii', 0, 4) === 'RIFF' &&
    buf.toString('ascii', 8, 12) === 'WEBP'
  ) {
    return 'image/webp';
  }
  return null;
}

function extForMime(mime: string): string {
  if (mime === 'image/png') return 'png';
  if (mime === 'image/webp') return 'webp';
  return 'jpg';
}

export async function persistKycImage(opts: {
  sellerId: string;
  kind: string;
  data: Buffer;
}): Promise<{ storageKey: string; mimeType: string; byteSize: number; sha256: string }> {
  const sellerId = sanitizeSellerId(opts.sellerId);
  if (opts.data.length === 0 || opts.data.length > KYC_MAX_BYTES) {
    throw Object.assign(new Error('KYC image must be 1 byte–5MB'), { status: 400, errorKey: 'err_kyc_size' });
  }
  const mime = detectKycMime(opts.data);
  if (!mime || !KYC_ALLOWED_MIME.has(mime)) {
    throw Object.assign(new Error('Only JPEG, PNG, or WebP KYC images are allowed'), {
      status: 400,
      errorKey: 'err_kyc_mime'
    });
  }
  const id = crypto.randomUUID();
  const kind = String(opts.kind || 'doc').replace(/[^A-Z0-9_]/g, '');
  const storageKey = `kyc/${sellerId}/${kind}/${id}.${extForMime(mime)}`;
  const abs = kycAbsPath(storageKey);
  if (!abs) throw new Error('Invalid KYC storage key');
  await fs.mkdir(path.dirname(abs), { recursive: true, mode: 0o700 });
  await fs.writeFile(abs, opts.data, { mode: 0o600 });
  const sha256 = crypto.createHash('sha256').update(opts.data).digest('hex');
  return { storageKey, mimeType: mime, byteSize: opts.data.length, sha256 };
}

function signPayload(storageKey: string, exp: number): string {
  return crypto.createHmac('sha256', mediaSecret()).update(`kyc:${storageKey}.${exp}`).digest('hex');
}

/** Relative signed path for API responses: /api/kyc-private/{key}?exp=&sig= */
export function signKycUrl(storageKey: string, origin?: string, ttlSeconds = KYC_SIGNED_TTL_SEC): string {
  const key = String(storageKey || '').replace(/^\/+/, '');
  if (!key.startsWith('kyc/') || key.includes('..')) return '';
  const exp = Math.floor(Date.now() / 1000) + Math.max(60, ttlSeconds);
  const sig = signPayload(key, exp);
  const pathPart = `/api/kyc-private/${key.split('/').map(encodeURIComponent).join('/')}?exp=${exp}&sig=${sig}`;
  const base = (origin || ENV.APP_URL || '').replace(/\/$/, '');
  return base ? `${base}${pathPart}` : pathPart;
}

export function verifyKycSignature(storageKey: string, expRaw: unknown, sigRaw: unknown): 'ok' | 'missing' | 'expired' | 'invalid' {
  const exp = Number(expRaw);
  const sig = String(sigRaw || '');
  if (!Number.isFinite(exp) || !sig) return 'missing';
  if (exp < Math.floor(Date.now() / 1000)) return 'expired';
  const expected = signPayload(storageKey, exp);
  const a = Buffer.from(expected);
  const b = Buffer.from(sig);
  if (a.length !== b.length) return 'invalid';
  if (!crypto.timingSafeEqual(a, b)) return 'invalid';
  return 'ok';
}

export function parseDataUrlOrBuffer(raw: unknown): Buffer | null {
  if (Buffer.isBuffer(raw)) return raw;
  const s = String(raw || '');
  const m = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.+)$/);
  if (m?.[1]) {
    try {
      return Buffer.from(m[1], 'base64');
    } catch {
      return null;
    }
  }
  // raw base64
  if (/^[A-Za-z0-9+/=\s]+$/.test(s) && s.length > 100) {
    try {
      return Buffer.from(s.replace(/\s+/g, ''), 'base64');
    } catch {
      return null;
    }
  }
  return null;
}
