// File: server/src/services/payments/providers/qi.ts
import { ENV } from '../../../config/env.js';
import { createDemoCheckout, getDemoCheckoutStatus } from '../demoStore.js';
import { providerDemoEnabled } from '../demoMode.js';
import { toIntegerIqd } from '../iqd.js';
import type {
  CreatePaymentInput,
  CreatePaymentResult,
  PaymentProvider,
  ProviderCredentials,
  ProviderStatus
} from '../types.js';
import { randomUUID } from 'crypto';

/** @deprecated Use demoStore — kept for legacy imports */
export function qiEnvIsDemo(): boolean {
  return providerDemoEnabled('QI');
}

function publicApiBase(): string {
  return (ENV.API_PUBLIC_URL || ENV.APP_URL || 'http://127.0.0.1:3010').replace(
    /\/$/,
    ''
  );
}

function qiApiBase(): string {
  const raw = String(ENV.QI_API_BASE || '').trim().replace(/\/$/, '');
  if (raw) return raw;
  return 'https://uat-sandbox-3ds-api.qi.iq/api/v1';
}

function qiTerminalId(credentials: ProviderCredentials): string {
  return String(credentials.accountId || ENV.QI_MERCHANT_ID || '').trim();
}

function qiBasicAuth(credentials: ProviderCredentials): string {
  const user = String(
    ENV.QI_USERNAME || credentials.accountId || 'paymentgatewaytest'
  ).trim();
  const pass = String(credentials.apiKey || ENV.QI_SECRET || '').trim();
  return `Basic ${Buffer.from(`${user}:${pass}`).toString('base64')}`;
}

/** Qi sandbox 3DS OTP often fails from mobile browsers — use frictionless card flow. */
function qiSandboxWithoutAuthenticate(): boolean {
  const qiEnv = String(ENV.QI_ENV || '').trim().toLowerCase();
  if (qiEnv !== 'sandbox') return false;
  const raw = String(ENV.QI_SANDBOX_WITHOUT_AUTHENTICATE || '').trim().toLowerCase();
  if (raw === '0' || raw === 'false' || raw === 'no') return false;
  if (raw === '1' || raw === 'true' || raw === 'yes') return true;
  return true;
}

/** Map Qi HTTP error bodies to stable buyer-facing errorKey values. */
export function classifyQiApiError(
  httpStatus: number,
  data: any
): { message: string; errorKey: string } {
  const nested = data?.error ?? data?.message ?? data;
  const code = Number(
    nested?.code ?? data?.code ?? data?.errorCode ?? NaN
  );
  const desc = String(
    nested?.description ||
      nested?.message ||
      (typeof nested === 'string' ? nested : '') ||
      data?.errorMessage ||
      data?.error ||
      ''
  ).trim();
  const lower = desc.toLowerCase();

  if (
    code === 14 ||
    /payment system by pan|invalid pan|invalid card|unknown pan|card number/i.test(
      lower
    )
  ) {
    return {
      message: 'Enter a valid card number.',
      errorKey: 'err_qi_card_number'
    };
  }
  if (/cvv|cvc|security code/i.test(lower)) {
    return {
      message: 'Enter a valid CVC.',
      errorKey: 'err_qi_card_cvc'
    };
  }
  if (/expir|exp date|expiry/i.test(lower)) {
    return {
      message: 'Enter a valid expiry (MM/YY).',
      errorKey: 'err_qi_card_expiry'
    };
  }
  if (
    /holder|cardholder/i.test(lower)
  ) {
    return {
      message: 'Enter the cardholder name.',
      errorKey: 'err_qi_card_holder'
    };
  }
  if (
    httpStatus === 402 ||
    /declin|do not honor|insufficient|not sufficient|authentication_failed|failed/i.test(
      lower
    )
  ) {
    return {
      message: 'Card was declined. Check details or try another card.',
      errorKey: 'err_qi_card_declined'
    };
  }
  return {
    message: desc
      ? `Qi create failed (${httpStatus}): ${desc.slice(0, 160)}`
      : `Qi create failed (${httpStatus}).`,
    errorKey: 'err_qi_charge_failed'
  };
}

/** Best-effort 3DS browser fingerprint from the buyer HTTP request. */
export function qiBrowserInfoFromRequest(req: {
  headers?: Record<string, string | string[] | undefined>;
  ip?: string;
  socket?: { remoteAddress?: string | null };
}): CreatePaymentInput['browserInfo'] {
  const h = req.headers || {};
  const accept = String(h.accept || 'text/html,application/xhtml+xml,*/*;q=0.8');
  const ua = String(
    h['user-agent'] ||
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36'
  );
  const forwarded = String(h['x-forwarded-for'] || '').split(',')[0]?.trim();
  const ip =
    forwarded ||
    String(req.ip || '').trim() ||
    String(req.socket?.remoteAddress || '127.0.0.1').replace(/^::ffff:/, '');
  const lang = String(h['accept-language'] || 'en-US').split(',')[0]?.trim() || 'en-US';
  return {
    browserAcceptHeader: accept.slice(0, 256),
    browserIp: ip.slice(0, 45),
    browserJavaEnabled: false,
    browserLanguage: lang.slice(0, 32),
    browserColorDepth: '24',
    browserScreenWidth: '412',
    browserScreenHeight: '892',
    browserTZ: '-180',
    browserUserAgent: ua.slice(0, 512)
  };
}

async function createLivePayment(
  input: CreatePaymentInput
): Promise<CreatePaymentResult> {
  const base = qiApiBase();
  const terminalId = qiTerminalId(input.credentials);
  if (!terminalId) {
    throw new Error('Qi terminal id is not configured (QI_MERCHANT_ID).');
  }

  const amount = toIntegerIqd(input.amountIqd);
  const requestId = randomUUID();
  const finishPaymentUrl = `${publicApiBase()}/api/payments/qi/return?orderId=${encodeURIComponent(input.orderId)}`;
  const notificationUrl = input.callbackUrl;

  const withCard = Boolean(input.paymentData?.pan);
  const res = await fetch(`${base}/payment`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Terminal-Id': terminalId,
      Authorization: qiBasicAuth(input.credentials)
    },
    body: JSON.stringify({
      requestId,
      amount,
      currency: 'IQD',
      locale: 'en_US',
      finishPaymentUrl,
      notificationUrl,
      // Hosted form uses web channel; in-app card charge stays off SuperQi appChannel.
      appChannel: withCard ? false : input.appChannel === true,
      ...(qiSandboxWithoutAuthenticate() ? { withoutAuthenticate: true } : {}),
      ...(withCard && input.paymentData
        ? {
            paymentData: {
              paymentType: 'CARD',
              pan: input.paymentData.pan,
              expDate: input.paymentData.expDate,
              cvv: input.paymentData.cvv,
              cardHolder: input.paymentData.cardHolder
            }
          }
        : {}),
      additionalInfo: {
        orderId: input.orderId,
        description: input.description,
        channel: withCard ? 'in_app_card' : input.appChannel ? 'superqi' : 'web'
      }
    })
  });

  const data: any = await res.json().catch(() => ({}));
  if (!res.ok) {
    const classified = classifyQiApiError(res.status, data);
    const err = new Error(classified.message) as Error & { errorKey?: string };
    err.errorKey = classified.errorKey;
    throw err;
  }

  const paymentId = String(data.paymentId || data.id || requestId);
  const formUrl = String(data.formUrl || data.payUrl || data.redirectUrl || '');
  const personalAppLink = String(
    data.personalAppLink || data.appLink || data.mobileAppLink || ''
  ).trim();
  // Strip any accidental sensitive echoes before attaching to order meta.
  const safeRaw: Record<string, unknown> = {
    paymentId: data.paymentId,
    status: data.status,
    amount: data.amount,
    currency: data.currency,
    maskedPan: data.maskedPan,
    formUrl: data.formUrl || null,
    authenticationStatus: data.authenticationStatus
  };
  return {
    externalPaymentId: paymentId,
    requestId,
    // Card create often returns SUCCESS with no formUrl — that is OK.
    payUrl: withCard ? null : formUrl || personalAppLink || null,
    personalAppLink: withCard ? null : personalAppLink || null,
    validUntil:
      data.validUntil ||
      data.expirationDate ||
      new Date(Date.now() + 15 * 60 * 1000).toISOString(),
    raw: safeRaw
  };
}

async function getLiveStatus(
  externalPaymentId: string,
  credentials: ProviderCredentials
): Promise<{ status: ProviderStatus; amountIqd?: number }> {
  const base = qiApiBase();
  const terminalId = qiTerminalId(credentials);
  const res = await fetch(
    `${base}/payment/${encodeURIComponent(externalPaymentId)}/status`,
    {
      headers: {
        'X-Terminal-Id': terminalId,
        Authorization: qiBasicAuth(credentials)
      }
    }
  );
  if (!res.ok) return { status: 'PENDING' };
  const data: any = await res.json().catch(() => ({}));
  const st = String(data.status || '').toUpperCase();
  let status: ProviderStatus = 'PENDING';
  if (st === 'SUCCESS' || st === 'PAID' || st === 'COMPLETED') status = 'PAID';
  else if (
    st === 'FAILED' ||
    st === 'DECLINED' ||
    st === 'CANCELLED' ||
    st === 'AUTHENTICATION_FAILED'
  ) {
    status = 'FAILED';
  } else if (st === 'EXPIRED') status = 'EXPIRED';
  // CREATED / AUTHENTICATION_REQUIRED / in-flight 3DS → keep polling
  return {
    status,
    amountIqd: data.amount != null ? toIntegerIqd(data.amount) : undefined
  };
}

export const qiProvider: PaymentProvider = {
  id: 'QI',

  async createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult> {
    if (providerDemoEnabled('QI')) {
      return createDemoCheckout('QI', input);
    }
    return createLivePayment(input);
  },

  async getStatus(externalPaymentId, credentials) {
    if (providerDemoEnabled('QI')) {
      return getDemoCheckoutStatus('QI', externalPaymentId);
    }
    return getLiveStatus(externalPaymentId, credentials);
  }
};
