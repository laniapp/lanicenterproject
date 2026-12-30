// File: server/src/services/payments/index.ts
import { ENV } from '../../config/env.js';
import { asiapayProvider } from './providers/asiapay.js';
import { fibProvider } from './providers/fib.js';
import { fastpayProvider } from './providers/fastpay.js';
import { zainProvider } from './providers/zain.js';
import { qiProvider } from './providers/qi.js';
import type { PaymentMethodId, PaymentProvider } from './types.js';

const providers: Record<Exclude<PaymentMethodId, 'COD'>, PaymentProvider> = {
  FIB: fibProvider,
  FASTPAY: fastpayProvider,
  ZAIN: zainProvider,
  QI: qiProvider,
  ASIAPAY: asiapayProvider
};

export function getProvider(method: Exclude<PaymentMethodId, 'COD'>): PaymentProvider {
  return providers[method];
}

/** Qi hosted form needs `appChannel: false`; native SuperQi SDK needs explicit `appChannel: true`. */
export function resolvePaymentAppChannel(
  method: PaymentMethodId,
  body: Record<string, unknown> | null | undefined
): boolean {
  const raw = body && typeof body === 'object' ? body : {};
  if (method === 'QI') {
    // In-app Lani card sheet never uses SuperQi appChannel / hosted form.
    if (resolveQiInAppCard(method, raw)) return false;
    // Never infer mobile channel from `clientChannel: app` — that breaks hosted card/3DS.
    return raw.appChannel === true && raw.qiNative === true;
  }
  return (
    raw.appChannel === true ||
    String(raw.clientChannel || '').trim().toLowerCase() === 'app'
  );
}

/**
 * Buyer Flutter app collects the card natively and POSTs to /qi/charge.
 * Web checkout should omit `qiInAppCard` to keep Qi hosted formUrl.
 */
export function resolveQiInAppCard(
  method: PaymentMethodId,
  body: Record<string, unknown> | null | undefined
): boolean {
  if (method !== 'QI') return false;
  const raw = body && typeof body === 'object' ? body : {};
  return raw.qiInAppCard === true || raw.qiInAppCard === 'true';
}

export function paymentCallbackUrl(method: Exclude<PaymentMethodId, 'COD'>): string {
  const base = (ENV.API_PUBLIC_URL || ENV.APP_URL).replace(/\/$/, '');
  const path =
    method === 'FIB'
      ? '/api/payments/fib/webhook'
      : method === 'FASTPAY'
        ? '/api/payments/fastpay/ipn'
        : method === 'ZAIN'
          ? '/api/payments/zain/callback'
          : method === 'ASIAPAY'
            ? '/api/payments/asiapay/webhook'
            : '/api/payments/qi/webhook';
  let url = `${base}${path}`;
  // Server-to-server providers: append shared secret (Zain is browser redirect + JWT — skip).
  const secret = String(process.env.PAYMENT_WEBHOOK_SECRET || '').trim();
  if (secret && method !== 'ZAIN') {
    url += `${url.includes('?') ? '&' : '?'}whsec=${encodeURIComponent(secret)}`;
  }
  return url;
}

export * from './types.js';
export * from './methods.js';
export * from './checkoutSplit.js';
export * from './iqd.js';
export * from './stock.js';
export * from './stockMeta.js';
export * from './markPaid.js';
