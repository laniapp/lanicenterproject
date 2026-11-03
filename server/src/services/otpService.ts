/**
 * Phone OTP delivery:
 * - WhatsApp → Meta Cloud API (never OTPIQ)
 * - Telegram / SMS → OTPIQ
 *
 * Buyer/supplier: messengers only (`telegram`, `whatsapp`).
 * Admin / seller-web may also use `sms`.
 *
 * OTPIQ API key: process.env.OTPIQ_API_TOKEN only — never hardcode secrets.
 * WhatsApp: WHATSAPP_TOKEN + WHATSAPP_PHONE_NUMBER_ID (+ template env).
 */
import crypto from 'crypto';
import { sendOtpViaWhatsApp, isWhatsAppOtpConfigured } from './whatsappOtpService.js';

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
  if (!allow || !value || isProductionEnv()) return {};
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

/** Map client channel → provider. */
export function normalizeUserOtpProvider(raw: unknown): OtpProvider | null {
  const p = String(raw || '').trim().toLowerCase();
  if (p === 'telegram' || p === 'telegram-message') return 'telegram';
  if (p === 'whatsapp' || p === 'whatsapp-message') return 'whatsapp';
  if (p === 'sms') return 'sms';
  if (p === '' || p === 'auto') return 'telegram';
  return null;
}

/**
 * Delivery order for the user-facing channel.
 * WhatsApp is Meta; Telegram/SMS are OTPIQ — never OTPIQ whatsapp.
 */
export function buildOtpDeliveryChain(
  preferred: OtpProvider | null,
  opts?: { allowSms?: boolean }
): OtpProvider[] {
  const allowSms = opts?.allowSms === true;
  const first = preferred || 'telegram';
  const chain: OtpProvider[] = [];
  const push = (p: OtpProvider) => {
    if (p === 'sms' && !allowSms) return;
    if (!chain.includes(p)) chain.push(p);
  };
  push(first);
  if (first === 'telegram') push('whatsapp');
  else if (first === 'whatsapp') push('telegram');
  else if (first === 'sms') {
    push('telegram');
    push('whatsapp');
  }
  // SMS is the last resort when Telegram and WhatsApp do not deliver.
  if (allowSms) push('sms');

  // Env override for default (no preferred): OTPIQ_PROVIDER_CHAIN historically listed
  // telegram,whatsapp — strip whatsapp from OTPIQ meaning; keep as delivery order.
  const envChain = String(process.env.OTPIQ_PROVIDER_CHAIN || process.env.OTP_PROVIDER_CHAIN || '')
    .split(/[,|]+/)
    .map((s) => normalizeUserOtpProvider(s.trim()))
    .filter((p): p is OtpProvider => !!p);
  if (envChain.length && !preferred) {
    return envChain.filter((p) => allowSms || p !== 'sms');
  }
  return chain.length ? chain : (['telegram', 'whatsapp'] as OtpProvider[]);
}

/** @deprecated use buildOtpDeliveryChain — kept for any external imports. */
export function buildOtpiqProviderChain(
  preferred: OtpProvider | null,
  opts?: { allowSms?: boolean }
): OtpProvider[] {
  // OTPIQ itself must never receive whatsapp — return OTPIQ-only subset of delivery chain
  return buildOtpDeliveryChain(preferred, opts).filter((p) => p !== 'whatsapp');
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

/**
 * Deliver phone OTP. Export name kept for callers.
 * WhatsApp → Meta Cloud API; Telegram/SMS → OTPIQ (no OTPIQ WhatsApp).
 */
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
  const preferred = normalizeUserOtpProvider(opts.preferredProvider);
  const allowSms = opts.allowSms === true;
  if (preferred === 'sms' && !allowSms) {
    return {
      code,
      delivered: false,
      providerUsed: null,
      attempts: [{ provider: 'sms', ok: false, error: 'SMS OTP is not allowed for this app' }],
      mock: false
    };
  }

  const chain = buildOtpDeliveryChain(preferred, { allowSms });
  const attempts: OtpSendResult['attempts'] = [];
  const requesterIp = isPublicRequesterIp(String(opts.requesterIp || '').trim())
    ? String(opts.requesterIp).trim()
    : '';

  const brand = String(process.env.OTP_BRAND_NAME || 'Lani Center');
  const senderId = String(process.env.OTPIQ_SENDER_ID || '').trim();
  const waReady = isWhatsAppOtpConfigured();
  const otpiqReady = Boolean(token);

  if (!otpiqReady && !waReady) {
    // Production never mocks a login code into logs or the API response.
    if (isProductionEnv()) {
      console.error('[OTP] providers are not configured');
      return { code, delivered: false, providerUsed: null, attempts, mock: false };
    }
    console.log(
      `[OTP] No OTPIQ_API_TOKEN / WhatsApp — local mock only → ${phoneNumber} via ${chain[0] || 'telegram'}`
    );
    return { code, delivered: false, providerUsed: chain[0] || 'telegram', attempts, mock: true };
  }

  for (const provider of chain) {
    if (provider === 'whatsapp') {
      try {
        const wa = await sendOtpViaWhatsApp(phoneNumber, code);
        attempts.push({
          provider: 'whatsapp',
          ok: wa.ok,
          error: wa.ok ? undefined : wa.error
        });
        if (wa.ok) {
          return {
            code,
            delivered: true,
            providerUsed: 'whatsapp',
            attempts,
            mock: false
          };
        }
        if (wa.mock) {
          console.warn(`[OTP] whatsapp skipped (not configured): ${wa.error}`);
        } else {
          console.warn(`[OTP] whatsapp failed: ${wa.error}`);
        }
      } catch (err: any) {
        attempts.push({
          provider: 'whatsapp',
          ok: false,
          error: err?.message || 'network error'
        });
        console.warn(`[OTP] whatsapp threw:`, err?.message || err);
      }
      continue;
    }

    // telegram | sms via OTPIQ only — never whatsapp
    if (!otpiqReady) {
      attempts.push({
        provider,
        ok: false,
        error: 'OTPIQ_API_TOKEN missing'
      });
      continue;
    }

    const body: Record<string, unknown> =
      provider === 'sms'
        ? {
            phoneNumber,
            provider: 'sms',
            smsType: senderId ? 'custom' : 'verification',
            ...(senderId
              ? { senderId, customMessage: buildTrilingualOtpMessage(code, brand) }
              : { verificationCode: code })
          }
        : {
            phoneNumber,
            provider: 'telegram',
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
          `[OTP] Delivered via ${provider}` +
            (Number.isFinite(result.cost) ? ` (cost ${result.cost} IQD)` : '') +
            ` → ${phoneNumber}`
        );
        return {
          code,
          delivered: true,
          providerUsed: provider,
          attempts,
          mock: false
        };
      }
      console.warn(`[OTP] ${provider} failed: ${result.error}`);
    } catch (err: any) {
      attempts.push({
        provider,
        ok: false,
        error: err?.message || 'network error'
      });
      console.warn(`[OTP] ${provider} threw:`, err?.message || err);
    }
  }

  console.warn(`[OTP] All providers failed for ${phoneNumber}. Code still valid for mock/local verify.`);
  return { code, delivered: false, providerUsed: null, attempts, mock: false };
}

export function createOtpCode(): string {
  const digits = Math.min(8, Math.max(4, Number(process.env.OTP_DIGITS) || 6));
  return generateOtpCode(digits);
}

const OTP_TTL_MS = Math.max(60_000, Number(process.env.OTP_TTL_MS) || 10 * 60 * 1000);

function otpPepper(): string {
  return String(process.env.OTP_HASH_PEPPER || process.env.JWT_SECRET || 'lanicenter-otp').trim();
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
  const phone = normalizeIraqPhone(phoneRaw);
  if (!phone || !code) return false;

  const row = await prisma.phoneOtp.findUnique({ where: { phone } });
  if (!row) return false;

  if (row.expiresAt.getTime() <= Date.now()) {
    await prisma.phoneOtp.delete({ where: { phone } }).catch(() => undefined);
    return false;
  }

  const expected = hashOtpCode(phone, code);
  const ok = timingSafeEqualHex(row.codeHash, expected);
  if (!ok) return false;

  await prisma.phoneOtp.delete({ where: { phone } }).catch(() => undefined);
  return true;
}
