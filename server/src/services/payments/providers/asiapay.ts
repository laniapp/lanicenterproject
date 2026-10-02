// File: server/src/services/payments/providers/asiapay.ts
import { randomUUID } from 'crypto';
import jwt from 'jsonwebtoken';
import { ENV } from '../../../config/env.js';
import { createDemoCheckout, getDemoCheckoutStatus } from '../demoStore.js';
import { providerDemoEnabled } from '../demoMode.js';
import { OFFICIAL_SANDBOX } from '../sandboxDefaults.js';
import { toIntegerIqd } from '../iqd.js';
import type {
  CreatePaymentInput,
  CreatePaymentResult,
  PaymentProvider,
  ProviderCredentials,
  ProviderStatus
} from '../types.js';

/** @deprecated Use demoMode — kept for legacy imports */
export function asiapayEnvIsDemo(): boolean {
  return providerDemoEnabled('ASIAPAY');
}

let cachedToken: { value: string; expiresAt: number } | null = null;

function publicApiBase(): string {
  return (ENV.API_PUBLIC_URL || ENV.APP_URL || 'http://127.0.0.1:3010').replace(
    /\/$/,
    ''
  );
}

function apiBase(): string {
  const raw = String(ENV.ASIAPAY_API_BASE || '').trim().replace(/\/$/, '');
  if (raw) return raw;
  return 'https://apitest.asiapay.iq:5443/apiaccess';
}

type AsiaPayConfig = {
  apiBase: string;
  appKey: string;
  appSecret: string;
  privateKey: string;
  appId: string;
  merchCode: string;
};

function resolveConfig(credentials: ProviderCredentials): AsiaPayConfig | null {
  const appKey = String(ENV.ASIAPAY_APP_KEY || '').trim();
  const appSecret = String(credentials.apiKey || ENV.ASIAPAY_APP_SECRET || '').trim();
  const privateKey = String(ENV.ASIAPAY_PRIVATE_KEY || '').trim();
  const appId = String(
    ENV.ASIAPAY_APP_ID || OFFICIAL_SANDBOX.ASIAPAY.appId
  ).trim();
  const merchCode = String(
    credentials.accountId ||
      ENV.ASIAPAY_MERCH_CODE ||
      OFFICIAL_SANDBOX.ASIAPAY.merchCode
  ).trim();
  if (!appKey || !appSecret || !privateKey || !appId || !merchCode) return null;
  return { apiBase: apiBase(), appKey, appSecret, privateKey, appId, merchCode };
}

function formatAmountIqd(amount: number): string {
  return `${toIntegerIqd(amount)}.00`;
}

function signBody(body: Record<string, unknown>, privateKey: string): string {
  return jwt.sign(body, privateKey, { algorithm: 'HS256' });
}

function parseExpiration(raw: string | undefined): number {
  const s = String(raw || '').trim();
  if (s.length >= 14) {
    const y = Number(s.slice(0, 4));
    const mo = Number(s.slice(4, 6)) - 1;
    const d = Number(s.slice(6, 8));
    const h = Number(s.slice(8, 10));
    const mi = Number(s.slice(10, 12));
    const sec = Number(s.slice(12, 14));
    const t = Date.UTC(y, mo, d, h, mi, sec);
    if (Number.isFinite(t)) return t;
  }
  return Date.now() + 55 * 60 * 1000;
}

async function fetchToken(config: AsiaPayConfig): Promise<string> {
  if (cachedToken && cachedToken.expiresAt > Date.now() + 30_000) {
    return cachedToken.value;
  }
  const res = await fetch(
    `${config.apiBase}/payment/gateway/payment/v1/token`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-APP-Key': config.appKey
      },
      body: JSON.stringify({ appSecret: config.appSecret })
    }
  );
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(
      `AsiaPay token failed (${res.status}): ${JSON.stringify(data).slice(0, 240)}`
    );
  }
  let token = String(data.token || '').trim();
  if (!token) throw new Error('AsiaPay token response missing token.');
  if (!token.toLowerCase().startsWith('bearer ')) token = `Bearer ${token}`;
  cachedToken = {
    value: token,
    expiresAt: parseExpiration(data.expirationDate)
  };
  return token;
}

async function signedPost(
  config: AsiaPayConfig,
  path: string,
  method: string,
  bizContent: Record<string, unknown>
): Promise<any> {
  const token = await fetchToken(config);
  const nonceStr = randomUUID().replace(/-/g, '');
  const timestamp = String(Math.floor(Date.now() / 1000));
  const unsigned = {
    biz_content: bizContent,
    method,
    nonce_str: nonceStr,
    sign_type: 'JWTSecret',
    timestamp,
    version: '1.0'
  };
  const sign = signBody(unsigned, config.privateKey);
  const body = { ...unsigned, sign };

  const res = await fetch(`${config.apiBase}${path}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-APP-Key': config.appKey,
      Authorization: token
    },
    body: JSON.stringify(body)
  });
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(
      `AsiaPay ${method} failed (${res.status}): ${JSON.stringify(data).slice(0, 280)}`
    );
  }
  const code = String(data.code ?? '');
  const result = String(data.result ?? '').toUpperCase();
  if (code !== '0' && result !== 'SUCCESS') {
    throw new Error(
      `AsiaPay ${method} rejected: ${String(data.msg || data.message || code).slice(0, 200)}`
    );
  }
  return data;
}

function mapOrderStatus(raw: string): ProviderStatus {
  const st = String(raw || '').toUpperCase();
  if (st === 'PAY_SUCCESS' || st === 'SUCCESS' || st === 'PAID') return 'PAID';
  if (st === 'PAY_FAILED' || st === 'FAILED' || st === 'CLOSED' || st === 'CANCELLED') {
    return 'FAILED';
  }
  if (st === 'EXPIRED' || st === 'TIMEOUT') return 'EXPIRED';
  return 'PENDING';
}

async function createLivePayment(
  input: CreatePaymentInput,
  config: AsiaPayConfig
): Promise<CreatePaymentResult> {
  const amount = formatAmountIqd(input.amountIqd);
  const redirectUrl = `${publicApiBase()}/api/payments/asiapay/return?orderId=${encodeURIComponent(input.orderId)}`;
  const tradeType = input.appChannel ? 'Cross-App' : 'Checkout';

  const data = await signedPost(
    config,
    '/payment/gateway/payment/v1/merchant/preOrder',
    'payment.preorder',
    {
      appid: config.appId,
      business_type: 'BuyGoods',
      merch_code: config.merchCode,
      merch_order_id: input.orderId,
      redirect_url: redirectUrl,
      notify_url: input.callbackUrl,
      timeout_express: '30m',
      title: input.description.slice(0, 120),
      total_amount: amount,
      trade_type: tradeType,
      trans_currency: 'IQD'
    }
  );

  const biz = data.biz_content || {};
  const payUrl = String(biz.redirect_url || biz.payUrl || '').trim() || null;
  const prepayId = String(biz.prepay_id || '').trim();
  return {
    externalPaymentId: input.orderId,
    payUrl,
    validUntil: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
    raw: {
      ...data,
      prepayId,
      merch_order_id: input.orderId
    }
  };
}

async function queryLiveStatus(
  merchOrderId: string,
  config: AsiaPayConfig
): Promise<{ status: ProviderStatus; amountIqd?: number }> {
  const data = await signedPost(
    config,
    '/payment/gateway/payment/v1/merchant/queryOrder',
    'payment.queryorder',
    {
      appid: config.appId,
      merch_code: config.merchCode,
      merch_order_id: merchOrderId
    }
  );
  const biz = data.biz_content || {};
  const status = mapOrderStatus(String(biz.order_status || ''));
  const amountIqd =
    biz.total_amount != null ? toIntegerIqd(biz.total_amount) : undefined;
  return { status, amountIqd };
}

export const asiapayProvider: PaymentProvider = {
  id: 'ASIAPAY',

  async createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult> {
    if (providerDemoEnabled('ASIAPAY')) {
      return createDemoCheckout('ASIAPAY', input);
    }
    const config = resolveConfig(input.credentials);
    if (!config) {
      throw new Error(
        'AsiaPay is not configured (ASIAPAY_APP_KEY, ASIAPAY_APP_SECRET, ASIAPAY_PRIVATE_KEY, ASIAPAY_APP_ID, ASIAPAY_MERCH_CODE).'
      );
    }
    return createLivePayment(input, config);
  },

  async getStatus(externalPaymentId, credentials) {
    if (providerDemoEnabled('ASIAPAY')) {
      return getDemoCheckoutStatus('ASIAPAY', externalPaymentId);
    }
    const config = resolveConfig(credentials);
    if (!config) return { status: 'PENDING' };
    try {
      return await queryLiveStatus(externalPaymentId, config);
    } catch {
      return { status: 'PENDING' };
    }
  }
};
