/**
 * Unified phone verification.
 * - WhatsApp → Meta Cloud API (not OTPIQ)
 * - Telegram / SMS → OTPIQ
 * - buyer / supplier → telegram, fallback whatsapp (no SMS)
 * - admin / seller-web → may use SMS (+ same messenger chain)
 */
import {
  createOtpCode,
  sendOtpViaOtpiq,
  normalizeIraqPhone,
  storePhoneOtp,
  normalizeUserOtpProvider,
  debugCodeField,
  type OtpProvider
} from './otpService.js';
import { assertDailyAbuse } from './dailyAbuseService.js';

export type PhoneApp = 'admin' | 'supplier' | 'buyer' | 'seller-web';
export type PhonePurpose = 'login' | 'signup' | 'verify';

export type PhoneVerifyStartOk = {
  mode: 'otp';
  phone: string;
  delivered: boolean;
  mock: boolean;
  debugCode?: string;
  provider: string | null;
  attempts?: Array<{ provider: string; ok: boolean; error?: string }>;
};

export function normalizePhoneApp(raw: unknown): PhoneApp {
  const a = String(raw || '').trim().toLowerCase();
  if (a === 'buyer' || a === 'storefront') return 'buyer';
  if (a === 'supplier' || a === 'seller') return 'supplier';
  if (a === 'seller-web' || a === 'web') return 'seller-web';
  if (a === 'admin' || a === 'platform' || a === 'staff') return 'admin';
  return 'admin';
}

export function normalizePhonePurpose(raw: unknown): PhonePurpose {
  const p = String(raw || '').trim().toLowerCase();
  if (p === 'login' || p === 'signin' || p === 'sign-in') return 'login';
  if (p === 'signup' || p === 'register' || p === 'sign-up') return 'signup';
  return 'verify';
}

function appAllowsSms(app: PhoneApp): boolean {
  return app === 'admin' || app === 'seller-web';
}

/** Reject SMS for buyer/supplier. */
export function assertSmsChannelAllowed(opts: {
  app: PhoneApp;
  channel: string;
}): void {
  const p = normalizeUserOtpProvider(opts.channel);
  if (p !== 'sms') return;
  if (appAllowsSms(opts.app)) return;
  throw Object.assign(
    new Error('SMS verification is not available. Use Telegram or WhatsApp.'),
    { status: 403, errorKey: 'err_sms_not_allowed' }
  );
}

/** @deprecated use assertSmsChannelAllowed */
export function assertLoginChannelAllowed(opts: {
  app: PhoneApp;
  channel: string;
  purpose: PhonePurpose;
}): void {
  assertSmsChannelAllowed({ app: opts.app, channel: opts.channel });
}

export function defaultVerifyChannel(_app: PhoneApp): string {
  return 'telegram';
}

export async function startPhoneVerification(opts: {
  phoneRaw: string;
  channel?: string | null;
  language?: string | null;
  requesterIp?: string | null;
  deviceId?: string | null;
  app?: string | null;
  purpose?: string | null;
}): Promise<PhoneVerifyStartOk> {
  const phone = normalizeIraqPhone(opts.phoneRaw);
  if (!phone || phone.length < 12) {
    throw Object.assign(new Error('Valid phone is required'), {
      status: 400,
      errorKey: 'err_phone_required'
    });
  }

  const app = normalizePhoneApp(opts.app);
  const rawChannel =
    String(opts.channel || '').trim().toLowerCase() || defaultVerifyChannel(app);
  assertSmsChannelAllowed({ app, channel: rawChannel });

  await assertDailyAbuse({
    action: 'otp_start',
    ip: opts.requesterIp,
    phone,
    deviceId: opts.deviceId
  });

  const preferred = normalizeUserOtpProvider(rawChannel) as OtpProvider | null;
  // Buyer and supplier prefer Telegram or WhatsApp, then SMS when OTPIQ is set.
  const allowSms =
      appAllowsSms(app) || Boolean(String(process.env.OTPIQ_API_TOKEN || '').trim());
  const code = createOtpCode();
  await storePhoneOtp(phone, code);
  const send = await sendOtpViaOtpiq(phone, code, {
    preferredProvider: preferred || 'telegram',
    requesterIp: opts.requesterIp,
    allowSms
  });

  if (!send.delivered && !send.mock) {
    throw Object.assign(
      new Error('Failed to deliver OTP via Telegram/WhatsApp. Try again.'),
      { status: 502, errorKey: 'err_otp_delivery_failed', attempts: send.attempts }
    );
  }

  return {
    mode: 'otp',
    phone,
    delivered: send.delivered,
    mock: send.mock,
    provider: send.providerUsed,
    attempts: send.attempts,
    ...debugCodeField(code, Boolean(send.mock))
  };
}

/** Legacy VerifySpeed complete — permanently disabled. */
export async function finishDeeplinkPhoneVerification(_opts: {
  verificationKey: string;
  token?: string | null;
  expectedPhone?: string | null;
}): Promise<never> {
  throw Object.assign(
    new Error('VerifySpeed is disabled. Enter the OTPIQ code from Telegram or WhatsApp.'),
    { status: 410, errorKey: 'err_verifyspeed_disabled' }
  );
}

export function publicVerifySpeedConfig() {
  return {
    enabled: false,
    clientKey: null,
    provider: 'otpiq+meta-whatsapp',
    methods: ['telegram', 'whatsapp'] as const,
    preferredMethod: 'telegram' as const,
    fallbackMethod: 'whatsapp' as const,
    policy: {
      smsApps: ['admin', 'seller-web'],
      /** Channels still available on these apps (Telegram/SMS via OTPIQ; WA via Meta). */
      otpApps: ['buyer', 'supplier', 'admin', 'seller-web'],
      otpIqOnlyApps: ['buyer', 'supplier', 'admin', 'seller-web'],
      verifySpeedOnlyApps: [] as string[],
      signupChannels: ['telegram', 'whatsapp'],
      channelOrder: ['telegram', 'whatsapp'],
      whatsappVia: 'meta_cloud_api',
      telegramVia: 'otpiq',
      smsVia: 'otpiq',
      verifyspeed: false
    }
  };
}
