/**
 * Phone OTP delivery through OTPIQ only.
 * One request, provider `whatsapp-sms`: WhatsApp first, SMS if WhatsApp cannot deliver.
 * API key: process.env.OTPIQ_API_TOKEN. Never hardcode it.
 */
import crypto from 'crypto';
import { allowLocalOtpDebug } from '../config/side.js';

const OTPIQ_URL = 'https://api.otpiq.com/api/sms';

export type OtpProvider = 'telegram' | 'whatsapp' | 'sms';

export type OtpSendResult = {
  code: string;
  delivered: boolean;
  providerUsed: string | null;
  attempts: Array<{ provider: string; ok: boolean; cost?: number; error?: string }>;
  mock: boolean;
};

/** True when NODE_ENV is production or prod. Login codes must not leave the server in that mode. */
export function isProductionEnv(): boolean {
  const n = String(process.env.NODE_ENV || '').toLowerCase();
  return n === 'production' || n === 'prod';
}

/** Login codes never leave the server in production, even if a provider is mocked. */
export function debugCodeField(
  code: string | undefined | null,
  allow = true
): { debugCode?: string } {
  const value = String(code || '').trim();
  if (!allow || !value || !allowLocalOtpDebug(process.env, true)) return {};
  return { debugCode: value };
}

/** Normalize Iraq numbers to E.164-ish digits: 9647XXXXXXXXX */
export function normalizeIraqPhone(raw: string): string {
  let digits = String(raw || '').replace(/[^\d+]/g, '');
  if (digits.startsWith('+')) digits = digits.slice(1);
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (digits.startsWith('0') && digits.length === 11) digits = `964${digits.slice(1)}`;
  if (digits.startsWith('7') && digits.length === 10) digits = `964${digits}`;
  return digits;
}

function generateOtpCode(digits = 6): string {
  const max = 10 ** digits;
  const n = crypto.randomInt(0, max);
  return String(n).padStart(digits, '0');
}

/**
 * One message, three languages (ckb → en → ar) + autofill hints (SMS custom only).
 */
export function buildTrilingualOtpMessage(code: string, brand = 'Lani Center'): string {
  const host = String(process.env.OTP_AUTOFILL_HOST || 'localhost').replace(/^https?:\/\//, '').split('/')[0];
  return [
    `کۆدی ${brand}: ${code}`,
    `${brand} code: ${code}`,
    `رمز ${brand}: ${code}`,
    '',
    code,
    '',
    `@${host} #${code}`
  ].join('\n');
}

/** Map a client channel to WhatsApp. SMS stays SMS. Old Telegram choices use WhatsApp. */
export function normalizeUserOtpProvider(raw: unknown): OtpProvider | null {
  const p = String(raw || '').trim().toLowerCase();
  if (
    p === '' ||
    p === 'auto' ||
    p === 'whatsapp' ||
    p === 'whatsapp-message' ||
    p === 'telegram' ||
    p === 'telegram-message'
  ) {
    return 'whatsapp';
  }
  if (p === 'sms') return 'sms';
  return null;
}

/** WhatsApp, then SMS. Telegram choices are treated as WhatsApp. */
export function buildOtpDeliveryChain(
  _preferred?: OtpProvider | null,
  _opts?: { allowSms?: boolean }
): OtpProvider[] {
  return ['whatsapp', 'sms'];
}

/** @deprecated use buildOtpDeliveryChain. */
export function buildOtpiqProviderChain(
  preferred?: OtpProvider | null,
  opts?: { allowSms?: boolean }
): OtpProvider[] {
  return buildOtpDeliveryChain(preferred, opts);
}

async function postOtpiq(
  token: string,
  body: Record<string, unknown>
): Promise<{ ok: boolean; cost?: number; error?: string; data?: any }> {
  const res = await fetch(OTPIQ_URL, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify(body)
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    return {
      ok: false,
      error: String(data?.message || data?.error || `HTTP ${res.status}`)
    };
  }
  return {
    ok: true,
    cost: Number(data?.cost),
    data
  };
}

export type SendOtpOpts = {
  preferredProvider?: string | null;
  /** End-user IP for OTPIQ antiFraud / per-IP rate limiting. */
  requesterIp?: string | null;
  /** Allow SMS in the fallback chain (admin / seller-web). */
  allowSms?: boolean;
};

const isPublicRequesterIp = (ip: string) => {
  const n = String(ip || '').trim();
  if (!n) return false;
  if (
    n === '127.0.0.1' ||
    n === '::1' ||
    n.startsWith('10.') ||
    n.startsWith('192.168.') ||
    /^172\.(1[6-9]|2\d|3[0-1])\./.test(n)
  ) {
    return false;
  }
  return true;
};

/** Deliver a phone code. OTPIQ tries WhatsApp, then SMS. */
export async function sendOtpViaOtpiq(
  phoneRaw: string,
  code: string,
  preferredProviderOrOpts?: string | null | SendOtpOpts
): Promise<OtpSendResult> {
  const opts: SendOtpOpts =
    preferredProviderOrOpts && typeof preferredProviderOrOpts === 'object'
      ? preferredProviderOrOpts
      : { preferredProvider: preferredProviderOrOpts as string | null | undefined };

  const phoneNumber = normalizeIraqPhone(phoneRaw);
  const token = String(process.env.OTPIQ_API_TOKEN || '').trim();
  const provider = 'whatsapp-sms';
  const attempts: OtpSendResult['attempts'] = [];
  const requesterIp = isPublicRequesterIp(String(opts.requesterIp || '').trim())
    ? String(opts.requesterIp).trim()
    : '';

  if (!token) {
    if (isProductionEnv()) {
      console.error('[OTP] OTPIQ_API_TOKEN is not set');
      return { code, delivered: false, providerUsed: null, attempts, mock: false };
    }
    console.log('[OTP] No OTPIQ_API_TOKEN — local mock only');
    return { code, delivered: false, providerUsed: provider, attempts, mock: true };
  }

  const body: Record<string, unknown> = {
    phoneNumber,
    provider,
    smsType: 'verification',
    verificationCode: code
  };
  if (requesterIp) body.antiFraud = { requesterIp };

  try {
    const result = await postOtpiq(token, body);
    attempts.push({
      provider,
      ok: result.ok,
      cost: result.cost,
      error: result.error
    });
    if (result.ok) {
      console.log(
        `[OTP] Accepted via ${provider}` +
          (Number.isFinite(result.cost) ? ` (cost ${result.cost} IQD)` : '')
      );
      return {
        code,
        delivered: true,
        providerUsed: provider,
        attempts,
        mock: false
      };
    }
    console.warn(`[OTP] ${provider} failed`);
  } catch (err: any) {
    attempts.push({
      provider,
      ok: false,
      error: err?.message || 'network error'
    });
    console.warn(`[OTP] ${provider} threw`);
  }

  return { code, delivered: false, providerUsed: null, attempts, mock: false };
}

export function createOtpCode(): string {
  const digits = Math.min(8, Math.max(4, Number(process.env.OTP_DIGITS) || 6));
  return generateOtpCode(digits);
}

const OTP_TTL_MS = Math.max(60_000, Number(process.env.OTP_TTL_MS) || 10 * 60 * 1000);

function otpPepper(): string {
  const value = String(process.env.OTP_HASH_PEPPER || process.env.JWT_SECRET || '').trim();
  if (!value) throw new Error('OTP_HASH_PEPPER or JWT_SECRET is required');
  return value;
}

export function hashOtpCode(phoneRaw: string, code: string): string {
  const phone = normalizeIraqPhone(phoneRaw);
  return crypto
    .createHash('sha256')
    .update(`${otpPepper()}:${phone}:${String(code).trim()}`)
    .digest('hex');
}

function timingSafeEqualHex(a: string, b: string): boolean {
  try {
    const ba = Buffer.from(a, 'hex');
    const bb = Buffer.from(b, 'hex');
    if (ba.length !== bb.length) return false;
    return crypto.timingSafeEqual(ba, bb);
  } catch {
    return false;
  }
}

/** Persist hashed OTP in DB (survives restarts; plaintext never written). */
export async function storePhoneOtp(phoneRaw: string, code: string): Promise<string> {
  const { prisma } = await import('../db.js');
  const phone = normalizeIraqPhone(phoneRaw);
  const codeHash = hashOtpCode(phone, code);
  const expiresAt = new Date(Date.now() + OTP_TTL_MS);
  await prisma.phoneOtp.upsert({
    where: { phone },
    create: { phone, codeHash, expiresAt },
    update: { codeHash, expiresAt }
  });
  return phone;
}

/** Verify + consume hashed OTP. Returns false if missing, wrong, or expired. */
export async function consumePhoneOtpCode(phoneRaw: string, code: string): Promise<boolean> {
  const { prisma } = await import('../db.js');
  const { recordOpsServiceEvent } = await import('./opsEventService.js');
  const phone = normalizeIraqPhone(phoneRaw);
  if (!phone || !code) {
    await recordOpsServiceEvent({
      kind: 'otp.verify_fail',
      phone: phoneRaw,
      success: false,
      errorKey: 'err_otp_missing'
    });
    return false;
  }

  const row = await prisma.phoneOtp.findUnique({ where: { phone } });
  if (!row) {
    await recordOpsServiceEvent({
      kind: 'otp.verify_fail',
      phone,
      success: false,
      errorKey: 'err_otp_not_found'
    });
    return false;
  }

  if (row.expiresAt.getTime() <= Date.now()) {
    await prisma.phoneOtp.delete({ where: { phone } }).catch(() => undefined);
    await recordOpsServiceEvent({
      kind: 'otp.verify_fail',
      phone,
      success: false,
      errorKey: 'err_otp_expired'
    });
    return false;
  }

  const expected = hashOtpCode(phone, code);
  const ok = timingSafeEqualHex(row.codeHash, expected);
  if (!ok) {
    await recordOpsServiceEvent({
      kind: 'otp.verify_fail',
      phone,
      success: false,
      errorKey: 'err_otp_wrong'
    });
    return false;
  }

  await prisma.phoneOtp.delete({ where: { phone } }).catch(() => undefined);
  await recordOpsServiceEvent({
    kind: 'otp.verify_ok',
    phone,
    success: true
  });
  return true;
}
