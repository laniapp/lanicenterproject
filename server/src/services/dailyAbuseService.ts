/**
 * Daily abuse counters for OTP / VerifySpeed starts.
 * Keys: ip (always), phone, device — any one over cap rejects.
 * Day bucket = Asia/Baghdad calendar date.
 */
import crypto from 'crypto';
import { prisma } from '../db.js';
import { normalizeIraqPhone } from './otpService.js';
import { getPlatformSettingNumber } from './promotions.js';

export type AbuseAction = 'otp_start' | 'email_otp';

export type AbuseKeyType = 'ip' | 'phone' | 'device' | 'email';

const DEFAULT_CAPS: Record<AbuseAction, Partial<Record<AbuseKeyType, number>>> = {
  // IP is shared across household/café NAT — keep high.
  // Phone + device stay tighter so one number/device cannot spam OTP.
  otp_start: { ip: 80, phone: 5, device: 8 },
  // Email 2FA codes — generous IP; tighter per mailbox.
  email_otp: { ip: 80, email: 12, device: 10 }
};

const CAP_SETTING_KEYS: Record<AbuseAction, Partial<Record<AbuseKeyType, string>>> = {
  otp_start: {
    ip: 'platform:otpDailyLimitIp',
    phone: 'platform:otpDailyLimitPhone',
    device: 'platform:otpDailyLimitDevice'
  },
  email_otp: {
    ip: 'platform:emailOtpDailyLimitIp',
    email: 'platform:emailOtpDailyLimitEmail',
    device: 'platform:emailOtpDailyLimitDevice'
  }
};

export function baghdadDay(d = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Baghdad',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit'
  }).format(d);
}

function hashKey(raw: string): string {
  return crypto.createHash('sha256').update(String(raw || '').trim()).digest('hex').slice(0, 40);
}

async function capFor(action: AbuseAction, keyType: AbuseKeyType): Promise<number> {
  const settingKey = CAP_SETTING_KEYS[action]?.[keyType];
  const fallback = DEFAULT_CAPS[action]?.[keyType];
  if (fallback == null) return Number.MAX_SAFE_INTEGER;
  const envKey =
    action === 'email_otp'
      ? keyType === 'ip'
        ? 'EMAIL_OTP_DAILY_LIMIT_IP'
        : keyType === 'email'
          ? 'EMAIL_OTP_DAILY_LIMIT_EMAIL'
          : keyType === 'device'
            ? 'EMAIL_OTP_DAILY_LIMIT_DEVICE'
            : ''
      : keyType === 'ip'
        ? 'OTP_DAILY_LIMIT_IP'
        : keyType === 'phone'
          ? 'OTP_DAILY_LIMIT_PHONE'
          : keyType === 'device'
            ? 'OTP_DAILY_LIMIT_DEVICE'
            : '';
  const envRaw = envKey ? Number(process.env[envKey]) : NaN;
  const envFallback =
    Number.isFinite(envRaw) && envRaw > 0 ? Math.round(envRaw) : fallback;
  if (!settingKey) return Math.max(1, envFallback);
  const n = await getPlatformSettingNumber(settingKey, envFallback);
  return Math.max(1, Math.round(n) || envFallback);
}

async function readCount(
  day: string,
  action: string,
  keyType: string,
  keyHash: string
): Promise<number> {
  const row = await (prisma as any).dailyAbuseCounter.findUnique({
    where: {
      day_action_keyType_keyHash: { day, action, keyType, keyHash }
    }
  });
  return Number(row?.count) || 0;
}

async function bumpCount(
  day: string,
  action: string,
  keyType: string,
  keyHash: string
): Promise<number> {
  const row = await (prisma as any).dailyAbuseCounter.upsert({
    where: {
      day_action_keyType_keyHash: { day, action, keyType, keyHash }
    },
    create: {
      day,
      action,
      keyType,
      keyHash,
      count: 1
    },
    update: { count: { increment: 1 } }
  });
  return Number(row.count) || 1;
}

export type DailyAbuseOpts = {
  action?: AbuseAction;
  ip?: string | null;
  phone?: string | null;
  email?: string | null;
  deviceId?: string | null;
};

type RemainingMap = Partial<Record<AbuseKeyType, number | null>>;

/**
 * Throws 429 err_daily_limit if any present key is already at/over cap.
 * On success increments all present keys.
 */
export async function assertDailyAbuse(opts: DailyAbuseOpts): Promise<{
  remaining: RemainingMap;
}> {
  const action: AbuseAction = opts.action || 'otp_start';
  const day = baghdadDay();
  const keys: { keyType: AbuseKeyType; raw: string }[] = [];
  const ip = String(opts.ip || '').trim();
  if (ip && DEFAULT_CAPS[action]?.ip != null) keys.push({ keyType: 'ip', raw: ip });
  const phone = normalizeIraqPhone(String(opts.phone || ''));
  if (phone && DEFAULT_CAPS[action]?.phone != null) keys.push({ keyType: 'phone', raw: phone });
  const email = String(opts.email || '').trim().toLowerCase();
  if (email && DEFAULT_CAPS[action]?.email != null) keys.push({ keyType: 'email', raw: email });
  const device = String(opts.deviceId || '').trim();
  if (device && DEFAULT_CAPS[action]?.device != null) keys.push({ keyType: 'device', raw: device });

  if (!keys.length) {
    return { remaining: {} };
  }

  for (const k of keys) {
    const cap = await capFor(action, k.keyType);
    const current = await readCount(day, action, k.keyType, hashKey(k.raw));
    if (current >= cap) {
      throw Object.assign(
        new Error(
          `Daily limit reached for ${k.keyType}. Try again tomorrow (Asia/Baghdad).`
        ),
        {
          status: 429,
          errorKey: 'err_daily_limit',
          limitType: k.keyType,
          limit: cap,
          used: current
        }
      );
    }
  }

  const remaining: RemainingMap = {};

  for (const k of keys) {
    const cap = await capFor(action, k.keyType);
    const next = await bumpCount(day, action, k.keyType, hashKey(k.raw));
    remaining[k.keyType] = Math.max(0, cap - next);
  }

  return { remaining };
}

export async function peekDailyAbuseRemaining(opts: DailyAbuseOpts): Promise<{
  day: string;
  limits: Partial<Record<AbuseKeyType, number>>;
  used: Partial<Record<AbuseKeyType, number | null>>;
  remaining: Partial<Record<AbuseKeyType, number | null>>;
}> {
  const action: AbuseAction = opts.action || 'otp_start';
  const day = baghdadDay();
  const limits: Partial<Record<AbuseKeyType, number>> = {};
  for (const keyType of Object.keys(DEFAULT_CAPS[action] || {}) as AbuseKeyType[]) {
    limits[keyType] = await capFor(action, keyType);
  }
  const used: Partial<Record<AbuseKeyType, number | null>> = {};
  const remaining: Partial<Record<AbuseKeyType, number | null>> = {};

  const check = async (keyType: AbuseKeyType, raw: string | null | undefined) => {
    if (limits[keyType] == null) return;
    let v = String(raw || '').trim();
    if (keyType === 'phone') v = normalizeIraqPhone(v);
    if (keyType === 'email') v = v.toLowerCase();
    if (!v) return;
    const c = await readCount(day, action, keyType, hashKey(v));
    used[keyType] = c;
    remaining[keyType] = Math.max(0, (limits[keyType] || 0) - c);
  };

  await check('ip', opts.ip);
  await check('phone', opts.phone);
  await check('email', opts.email);
  await check('device', opts.deviceId);

  return { day, limits, used, remaining };
}

export async function getOtpDailyLimitSettings(): Promise<{
  ip: number;
  phone: number;
  device: number;
}> {
  return {
    ip: await capFor('otp_start', 'ip'),
    phone: await capFor('otp_start', 'phone'),
    device: await capFor('otp_start', 'device')
  };
}

export async function getEmailOtpDailyLimitSettings(): Promise<{
  ip: number;
  email: number;
  device: number;
}> {
  return {
    ip: await capFor('email_otp', 'ip'),
    email: await capFor('email_otp', 'email'),
    device: await capFor('email_otp', 'device')
  };
}

/**
 * Reset today's counters for one key (phone / device / ip / email).
 * Used by OPS Services desk after verifying the support case.
 */
export async function resetDailyAbuseKey(opts: {
  action?: AbuseAction;
  keyType: AbuseKeyType;
  raw: string;
}): Promise<{ deleted: number; day: string; keyType: AbuseKeyType }> {
  const action: AbuseAction = opts.action || 'otp_start';
  const day = baghdadDay();
  let raw = String(opts.raw || '').trim();
  if (opts.keyType === 'phone') raw = normalizeIraqPhone(raw);
  if (opts.keyType === 'email') raw = raw.toLowerCase();
  if (!raw) {
    throw Object.assign(new Error('Key value is required'), {
      status: 400,
      errorKey: 'err_abuse_key_required'
    });
  }
  const keyHash = hashKey(raw);
  const result = await (prisma as any).dailyAbuseCounter.deleteMany({
    where: { day, action, keyType: opts.keyType, keyHash }
  });
  return { deleted: Number(result?.count) || 0, day, keyType: opts.keyType };
}
