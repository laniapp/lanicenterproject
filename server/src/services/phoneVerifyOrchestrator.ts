/**
 * Unified phone verification.
 * OTPIQ sends WhatsApp first and falls back to SMS.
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
import { allowLocalOtpDebug } from '../config/side.js';
import { assertDailyAbuse } from './dailyAbuseService.js';
import { recordOpsServiceEvent } from './opsEventService.js';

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
    new Error('SMS verification is not available. Use WhatsApp.'),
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
  return 'whatsapp';
}

export async function startPhoneVerification(opts: {
  phoneRaw: string;
  channel?: string | null;
  language?: string | null;
  requesterIp?: string | null;
  deviceId?: string | null;
  app?: string | null;
  purpose?: string | null;
  /// Operator desk sends a code even when the daily limit is already used.
  skipAbuse?: boolean;
  /// True only when the TCP peer is this machine. Forwarded headers do not count.
  localDebug?: boolean;
}): Promise<PhoneVerifyStartOk> {
  const phone = normalizeIraqPhone(opts.phoneRaw);
  if (!phone || phone.length < 12) {
    throw Object.assign(new Error('Valid phone is required'), {
      status: 400,
      errorKey: 'err_phone_required'
    });
  }

  const app = normalizePhoneApp(opts.app);
  const purpose = normalizePhonePurpose(opts.purpose);
  const rawChannel =
    String(opts.channel || '').trim().toLowerCase() || defaultVerifyChannel(app);

  if (!opts.skipAbuse) {
    try {
      await assertDailyAbuse({
        action: 'otp_start',
        ip: opts.requesterIp,
        phone,
        deviceId: opts.deviceId
      });
    } catch (err: unknown) {
      const failed = err as { errorKey?: string; limitType?: string; used?: number | null; limit?: number | null };
      await recordOpsServiceEvent({
        kind: 'otp.abuse',
        app,
        purpose,
        phone,
        success: false,
        errorKey: failed.errorKey || 'err_daily_limit',
        channel: rawChannel,
        meta: {
          limitType: failed.limitType || null,
          used: failed.used ?? null,
          limit: failed.limit ?? null
        }
      });
      throw err;
    }
  }

  const preferred = normalizeUserOtpProvider(rawChannel) as OtpProvider | null;
  const localCode = allowLocalOtpDebug(process.env, opts.localDebug === true);
  const code = createOtpCode();
  await storePhoneOtp(phone, code);
  const send = await sendOtpViaOtpiq(phone, code, {
    preferredProvider: preferred || 'whatsapp',
    requesterIp: opts.requesterIp,
    allowSms: true
  });

  if (!send.delivered && !send.mock) {
    await recordOpsServiceEvent({
      kind: 'otp.fail',
      app,
      purpose,
      phone,
      success: false,
      errorKey: 'err_otp_delivery_failed',
      channel: send.providerUsed || preferred || rawChannel,
      meta: { attempts: send.attempts || [] }
    });
    if (!localCode) {
      throw Object.assign(
        new Error('The code could not be sent. Try again.'),
        { status: 502, errorKey: 'err_otp_delivery_failed', attempts: send.attempts }
      );
    }
    console.warn('[OTP] provider did not deliver. Local work API returns the code on this machine only.');
    return {
      mode: 'otp',
      phone,
      delivered: false,
      mock: true,
      provider: send.providerUsed,
      attempts: send.attempts,
      ...debugCodeField(code, true)
    };
  }

  await recordOpsServiceEvent({
    kind: 'otp.send',
    app,
    purpose,
    phone,
    success: true,
    channel: send.providerUsed || preferred || rawChannel,
    meta: { mock: Boolean(send.mock), attempts: send.attempts || [] }
  });

  return {
    mode: 'otp',
    phone,
    delivered: send.delivered,
    mock: send.mock,
    provider: send.providerUsed,
    attempts: send.attempts,
    ...debugCodeField(code, Boolean(send.mock) && localCode)
  };
}

/** Legacy VerifySpeed complete — permanently disabled. */
export async function finishDeeplinkPhoneVerification(_opts: {
  verificationKey: string;
  token?: string | null;
  expectedPhone?: string | null;
}): Promise<never> {
  throw Object.assign(
    new Error('VerifySpeed is disabled. Enter the code from WhatsApp or the text message.'),
    { status: 410, errorKey: 'err_verifyspeed_disabled' }
  );
}

export function publicVerifySpeedConfig() {
  return {
    enabled: false,
    clientKey: null,
    provider: 'otpiq',
    methods: ['whatsapp', 'sms'] as const,
    preferredMethod: 'whatsapp' as const,
    fallbackMethod: 'sms' as const,
    policy: {
      smsApps: ['buyer', 'supplier', 'admin', 'seller-web'],
      otpApps: ['buyer', 'supplier', 'admin', 'seller-web'],
      otpIqOnlyApps: ['buyer', 'supplier', 'admin', 'seller-web'],
      verifySpeedOnlyApps: [] as string[],
      signupChannels: ['whatsapp', 'sms'],
      channelOrder: ['whatsapp', 'sms'],
      whatsappVia: 'otpiq',
      smsVia: 'otpiq',
      verifyspeed: false
    }
  };
}
