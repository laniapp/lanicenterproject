/**
 * VerifySpeed (verifyspeed.com) — WhatsApp / Telegram *message* deeplink verify.
 * OTPIQ remains SMS-only for classic OTP codes.
 *
 * Message flow:
 * 1) POST create (server-key) → deepLink + verificationKey
 * 2) Persist pending expectedPhone (DB)
 * 3) Client opens deepLink (WA/TG)
 * 4) Poll GET /v1/sdk/token with verification-key + client-key until token appears
 * 5) Decrypt / verify token → confirmed phone → store one-time proof OTP
 */
import crypto from 'crypto';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import { normalizeIraqPhone, storePhoneOtp, createOtpCode } from './otpService.js';

const VS_BASE = 'https://api.verifyspeed.com/v1';
const PENDING_TTL_MS = 10 * 60_000;

export type VsMessageMethod = 'whatsapp-message' | 'telegram-message';

export function isVerifySpeedConfigured(): boolean {
  return Boolean(String(ENV.VERIFYSPEED_SERVER_KEY || '').trim());
}

export function verifySpeedClientKeyPublic(): string {
  return String(ENV.VERIFYSPEED_CLIENT_KEY || '').trim();
}

/** Iraq/local digits → E.164 (+964…). */
export function toE164(phoneRaw: string): string {
  const digits = normalizeIraqPhone(phoneRaw);
  if (!digits) return '';
  return digits.startsWith('+') ? digits : `+${digits}`;
}

export function e164ToIraqDigits(e164: string): string {
  return normalizeIraqPhone(e164);
}

/** Compare phones ignoring + / leading zeros differences (last 10 national digits). */
export function phonesMatch(a: string, b: string): boolean {
  const na = normalizeIraqPhone(a);
  const nb = normalizeIraqPhone(b);
  if (!na || !nb) return false;
  if (na === nb) return true;
  const ta = na.replace(/\D/g, '');
  const tb = nb.replace(/\D/g, '');
  if (ta === tb) return true;
  if (ta.length >= 10 && tb.length >= 10 && ta.slice(-10) === tb.slice(-10)) {
    return true;
  }
  return false;
}

export function channelToVsMethod(channel: string | null | undefined): VsMessageMethod | null {
  const c = String(channel || '').trim().toLowerCase();
  if (c === 'whatsapp' || c === 'whatsapp-message') return 'whatsapp-message';
  if (c === 'telegram' || c === 'telegram-message') return 'telegram-message';
  return null;
}

function serverKey(): string {
  return String(ENV.VERIFYSPEED_SERVER_KEY || '').trim();
}

function clientKey(): string {
  return String(ENV.VERIFYSPEED_CLIENT_KEY || '').trim();
}

async function vsFetch(
  path: string,
  init: RequestInit & { serverAuth?: boolean } = {}
): Promise<{ ok: boolean; status: number; json: any; text: string }> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...(init.headers as Record<string, string> | undefined)
  };
  if (init.serverAuth !== false) {
    const key = serverKey();
    if (!key) throw new Error('VERIFYSPEED_SERVER_KEY is not configured');
    headers['server-key'] = key;
  }
  const res = await fetch(`${VS_BASE}${path}`, { ...init, headers });
  const text = await res.text();
  let json: any = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = null;
  }
  return { ok: res.ok, status: res.status, json, text };
}

async function persistPending(opts: {
  verificationKey: string;
  expectedPhone: string;
  methodName: string;
  language: string;
}): Promise<void> {
  const expiresAt = new Date(Date.now() + PENDING_TTL_MS);
  await (prisma as any).verifySpeedPending.upsert({
    where: { verificationKey: opts.verificationKey },
    create: {
      verificationKey: opts.verificationKey,
      expectedPhone: opts.expectedPhone,
      methodName: opts.methodName,
      language: opts.language,
      expiresAt
    },
    update: {
      expectedPhone: opts.expectedPhone,
      methodName: opts.methodName,
      language: opts.language,
      expiresAt
    }
  });
}

async function loadPending(verificationKey: string): Promise<{
  expectedPhone: string;
  methodName: string;
  language: string;
  expiresAt: Date;
} | null> {
  const row = await (prisma as any).verifySpeedPending.findUnique({
    where: { verificationKey }
  });
  if (!row) return null;
  if (new Date(row.expiresAt).getTime() < Date.now()) {
    await (prisma as any).verifySpeedPending
      .delete({ where: { verificationKey } })
      .catch(() => null);
    return null;
  }
  return {
    expectedPhone: String(row.expectedPhone),
    methodName: String(row.methodName),
    language: String(row.language || 'en'),
    expiresAt: new Date(row.expiresAt)
  };
}

async function clearPending(verificationKey: string): Promise<void> {
  await (prisma as any).verifySpeedPending
    .delete({ where: { verificationKey } })
    .catch(() => null);
}

export async function createMessageVerification(opts: {
  methodName: VsMessageMethod;
  language?: string | null;
  expectedPhone: string;
}): Promise<{ methodName: string; verificationKey: string; deepLink: string }> {
  const expectedPhone = normalizeIraqPhone(opts.expectedPhone);
  if (!expectedPhone || expectedPhone.length < 12) {
    throw new Error('Valid phone is required for VerifySpeed');
  }
  const language = (() => {
    const raw = String(opts.language || '').toLowerCase();
    if (raw.startsWith('ckb') || raw.includes('ku')) return 'ckb';
    if (raw.startsWith('ar')) return 'ar';
    if (raw.startsWith('en')) return 'en';
    return 'en';
  })();

  const { ok, status, json, text } = await vsFetch('/verifications/create', {
    method: 'POST',
    body: JSON.stringify({
      methodName: opts.methodName,
      language
    })
  });
  if (!ok) {
    throw new Error(
      json?.title || json?.error || text || `VerifySpeed create failed (${status})`
    );
  }
  const verificationKey = String(json?.verificationKey || '').trim();
  const deepLink = String(json?.deepLink || '').trim();
  if (!verificationKey || !deepLink) {
    throw new Error('VerifySpeed create returned no deepLink/verificationKey');
  }

  await persistPending({
    verificationKey,
    expectedPhone,
    methodName: opts.methodName,
    language
  });

  return {
    methodName: String(json?.methodName || opts.methodName),
    verificationKey,
    deepLink
  };
}

/** Poll client SDK token endpoint (verification-key + client-key). */
export async function pollVerificationToken(
  verificationKey: string
): Promise<string | null> {
  const key = String(verificationKey || '').trim();
  if (!key) return null;
  const ck = clientKey();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'verification-key': key,
    platform: 'android'
  };
  if (ck) headers['client-key'] = ck;

  const res = await fetch(`${VS_BASE}/sdk/token`, { method: 'GET', headers });
  const text = await res.text();
  if (!res.ok) {
    if (process.env.NODE_ENV !== 'production') {
      console.warn('[verifyspeed] poll token', res.status, text.slice(0, 200));
    }
    return null;
  }
  let data: { token?: string } | null = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = null;
  }
  const token = String(data?.token || '').trim();
  return token || null;
}

export type DecryptedVsToken = {
  phoneNumber: string;
  methodName: string;
  verificationKey: string;
  dateOfVerification: Date;
};

/** Local AES decrypt (same scheme as VerifySpeed EncryptionTool). */
export function decryptVerificationToken(token: string): DecryptedVsToken {
  const key = serverKey();
  if (!key) throw new Error('VERIFYSPEED_SERVER_KEY is not configured');
  if (!token) throw new Error('Empty verification token');

  const cipherBytes = Buffer.from(token, 'base64');
  const aesKey = crypto.createHash('sha256').update(key, 'utf8').digest();
  const iv = cipherBytes.subarray(0, 16);
  const data = cipherBytes.subarray(16);
  const decipher = crypto.createDecipheriv('aes-256-cbc', aesKey, iv);
  const decrypted = Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8');
  const parts = decrypted.split('|');
  if (parts.length < 4) throw new Error('Invalid VerifySpeed token format');

  const phoneNumber = parts[0];
  const dateOfVerification = new Date(parts[1]);
  if (Number.isNaN(dateOfVerification.getTime())) {
    throw new Error('Invalid VerifySpeed token timestamp');
  }
  if (dateOfVerification.getTime() + 5 * 60_000 < Date.now()) {
    throw new Error('VerifySpeed token expired');
  }

  return {
    phoneNumber,
    dateOfVerification,
    methodName: parts[2],
    verificationKey: parts[3]
  };
}

/** Prefer API verify (firstTimeVerified) then fall back to local decrypt. */
export async function resolveVerificationToken(
  token: string
): Promise<DecryptedVsToken & { firstTimeVerified?: boolean }> {
  try {
    const { ok, json } = await vsFetch('/verifications/result', {
      method: 'GET',
      headers: { token },
      serverAuth: true
    });
    if (ok && json?.phoneNumber) {
      return {
        phoneNumber: String(json.phoneNumber),
        methodName: String(json.methodName || ''),
        verificationKey: String(json.verificationKey || ''),
        dateOfVerification: new Date(json.dateOfVerification || Date.now()),
        firstTimeVerified: Boolean(json.firstTimeVerified)
      };
    }
  } catch {
    /* fall through to local decrypt */
  }
  return decryptVerificationToken(token);
}

/**
 * After user finishes WA/TG message verify:
 * poll token → match expected phone → store a one-time proof code (reuse phoneOtp).
 */
export async function completeMessageVerification(opts: {
  verificationKey: string;
  token?: string | null;
  expectedPhone?: string | null;
}): Promise<
  | { status: 'pending' }
  | {
      status: 'ok';
      phone: string;
      code: string;
      methodName: string;
    }
> {
  const verificationKey = String(opts.verificationKey || '').trim();
  if (!verificationKey) throw new Error('verificationKey required');

  const pending = await loadPending(verificationKey);

  let token = String(opts.token || '').trim();
  if (!token) {
    token = (await pollVerificationToken(verificationKey)) || '';
  }
  if (!token) return { status: 'pending' };

  const resolved = await resolveVerificationToken(token);
  const verifiedDigits = e164ToIraqDigits(resolved.phoneNumber);
  const expected =
    normalizeIraqPhone(opts.expectedPhone || '') || pending?.expectedPhone || '';

  if (expected && verifiedDigits && !phonesMatch(expected, verifiedDigits)) {
    throw Object.assign(
      new Error(
        `Verified phone ${verifiedDigits} does not match expected ${expected}`
      ),
      { status: 400, errorKey: 'err_phone_mismatch' }
    );
  }
  if (!verifiedDigits || verifiedDigits.length < 12) {
    throw new Error('VerifySpeed returned an invalid phone number');
  }

  const code = createOtpCode();
  await storePhoneOtp(verifiedDigits, code);
  await clearPending(verificationKey);

  return {
    status: 'ok',
    phone: verifiedDigits,
    code,
    methodName: resolved.methodName || pending?.methodName || ''
  };
}
