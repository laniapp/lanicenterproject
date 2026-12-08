// File: server/src/services/payments/providers/zain.ts
import { randomUUID } from 'crypto';
import jwt from 'jsonwebtoken';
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

type TokenCache = { token: string; expiresAt: number };

let oauthCache: TokenCache | null = null;

const ZAIN_FETCH_MS = Math.max(
  3000,
  Math.min(15000, Number(process.env.ZAINCASH_FETCH_TIMEOUT_MS) || 8000)
);

async function fetchWithTimeout(
  url: string,
  init: RequestInit = {},
  ms = ZAIN_FETCH_MS
): Promise<Response> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), ms);
  try {
    return await fetch(url, { ...init, signal: ctrl.signal });
  } catch (err: any) {
    if (err?.name === 'AbortError') {
      throw new Error(`ZainCash request timed out after ${ms}ms (${url})`);
    }
    throw err;
  } finally {
    clearTimeout(timer);
  }
}

function zainEnvIsTest(): boolean {
  return ENV.ZAINCASH_ENV !== 'production';
}

/** API v2 base (docs.zaincash.iq). */
function v2BaseUrl(): string {
  const explicit = String(ENV.ZAINCASH_BASE_URL || '').trim().replace(/\/$/, '');
  if (explicit) return explicit;
  return zainEnvIsTest()
    ? 'https://pg-api-uat.zaincash.iq'
    : 'https://pg-api.zaincash.iq';
}

function hasV2Credentials(credentials: ProviderCredentials): boolean {
  // v2 uses OAuth client id + secret (or platform env overrides).
  return Boolean(
    (credentials.accountId && credentials.apiKey) ||
      (ENV.ZAINCASH_CLIENT_ID && ENV.ZAINCASH_CLIENT_SECRET)
  );
}

function resolveV2Client(credentials: ProviderCredentials): {
  clientId: string;
  clientSecret: string;
  apiKey?: string;
} {
  const clientId =
    String(ENV.ZAINCASH_CLIENT_ID || '').trim() ||
    String(credentials.accountId || '').trim();
  const clientSecret =
    String(ENV.ZAINCASH_CLIENT_SECRET || '').trim() ||
    String(credentials.apiKey || '').trim();
  const apiKey = String(ENV.ZAINCASH_API_KEY || '').trim() || undefined;
  if (!clientId || !clientSecret) {
    throw new Error('ZainCash v2 client id/secret are not configured');
  }
  return { clientId, clientSecret, apiKey };
}

async function getV2AccessToken(clientId: string, clientSecret: string): Promise<string> {
  const now = Date.now();
  if (oauthCache && oauthCache.expiresAt > now + 60_000) {
    return oauthCache.token;
  }
  const body = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: clientId,
    client_secret: clientSecret,
    scope: 'payment:read payment:write'
  });
  const res = await fetchWithTimeout(`${v2BaseUrl()}/oauth2/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body
  });
  const data: any = await res.json().catch(() => ({}));
  const accessToken = String(data?.access_token || '').trim();
  if (!res.ok || !accessToken) {
    throw new Error(
      `ZainCash OAuth failed (${res.status}): ${JSON.stringify(data).slice(0, 240)}`
    );
  }
  const expiresIn = Number(data?.expires_in) || 3600;
  oauthCache = {
    token: accessToken,
    expiresAt: now + expiresIn * 1000
  };
  return accessToken;
}

async function createPaymentV2(
  input: CreatePaymentInput
): Promise<CreatePaymentResult> {
  const { clientId, clientSecret } = resolveV2Client(input.credentials);
  const token = await getV2AccessToken(clientId, clientSecret);
  const amount = toIntegerIqd(input.amountIqd);
  const callback = input.callbackUrl;
  const payload = {
    language: 'en',
    externalReferenceId: randomUUID(),
    orderId: input.orderId,
    serviceType: 'Lani',
    amount: { value: String(amount), currency: 'IQD' },
    redirectUrls: {
      successUrl: callback,
      failureUrl: callback
    }
  };

  const res = await fetchWithTimeout(
    `${v2BaseUrl()}/api/v2/payment-gateway/transaction/init`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(payload)
    }
  );
  const data: any = await res.json().catch(() => ({}));
  const txId = String(
    data?.transactionDetails?.transactionId || data?.transactionId || ''
  ).trim();
  const redirectUrl = String(data?.redirectUrl || '').trim();
  if (!res.ok || !txId || !redirectUrl) {
    throw new Error(
      `ZainCash v2 init failed (${res.status}): ${JSON.stringify(data).slice(0, 300)}`
    );
  }
  return {
    externalPaymentId: txId,
    payUrl: redirectUrl,
    validUntil: data?.expiryTime
      ? new Date(data.expiryTime).toISOString()
      : new Date(Date.now() + 15 * 60 * 1000).toISOString(),
    raw: data
  };
}

async function getStatusV2(
  externalPaymentId: string,
  credentials: ProviderCredentials
): Promise<{ status: ProviderStatus; amountIqd?: number }> {
  const { clientId, clientSecret } = resolveV2Client(credentials);
  const token = await getV2AccessToken(clientId, clientSecret);
  const res = await fetchWithTimeout(
    `${v2BaseUrl()}/api/v2/payment-gateway/transaction/inquiry/${encodeURIComponent(externalPaymentId)}`,
    { headers: { Authorization: `Bearer ${token}` } }
  );
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok) {
    return { status: 'PENDING' };
  }
  const st = String(
    data?.transactionDetails?.status ||
      data?.status ||
      data?.currentStatus ||
      ''
  ).toLowerCase();
  let status: ProviderStatus = 'PENDING';
  if (st === 'success' || st === 'completed' || st === 'paid') status = 'PAID';
  else if (
    st === 'failed' ||
    st === 'cancelled' ||
    st === 'canceled' ||
    st === 'expired'
  ) {
    status = st === 'expired' ? 'EXPIRED' : 'FAILED';
  }
  const amountRaw =
    data?.transactionDetails?.amount?.value ?? data?.amount?.value ?? data?.amount;
  return {
    status,
    amountIqd: amountRaw != null ? toIntegerIqd(amountRaw) : undefined
  };
}

/** Legacy JWT merchant API (test.zaincash.iq / api.zaincash.iq). */
function legacyInitUrl(): string {
  const raw = String(ENV.ZAINCASH_INIT_URL || '').trim();
  if (raw) return raw;
  return zainEnvIsTest()
    ? 'https://test.zaincash.iq/transaction/init'
    : 'https://api.zaincash.iq/transaction/init';
}

function legacyPayPage(id: string): string {
  const base =
    String(ENV.ZAINCASH_PAY_URL || '').trim() ||
    (zainEnvIsTest()
      ? 'https://test.zaincash.iq/transaction/pay'
      : 'https://api.zaincash.iq/transaction/pay');
  const joiner = base.includes('?') ? '&' : '?';
  return `${base}${joiner}id=${encodeURIComponent(id)}`;
}

async function createPaymentLegacy(
  input: CreatePaymentInput
): Promise<CreatePaymentResult> {
  const amount = toIntegerIqd(input.amountIqd);
  const token = jwt.sign(
    {
      amount,
      serviceType: 'Lani',
      msisdn: input.credentials.accountId.includes('@')
        ? undefined
        : input.credentials.accountId,
      orderId: input.orderId,
      redirectUrl: input.callbackUrl,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 60 * 60
    },
    input.credentials.apiKey
  );

  const body = new URLSearchParams({
    token,
    merchantId: input.credentials.accountId,
    lang: 'en'
  });

  const res = await fetchWithTimeout(legacyInitUrl(), {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body
  });
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok || !data?.id) {
    throw new Error(
      `ZainCash legacy init failed (${res.status}): ${JSON.stringify(data).slice(0, 240)}`
    );
  }
  return {
    externalPaymentId: String(data.id),
    payUrl: legacyPayPage(String(data.id)),
    validUntil: new Date(Date.now() + 15 * 60 * 1000).toISOString(),
    raw: data
  };
}

function preferV2(): boolean {
  return Boolean(
    String(ENV.ZAINCASH_CLIENT_ID || '').trim() &&
      String(ENV.ZAINCASH_CLIENT_SECRET || '').trim()
  );
}

export const zainProvider: PaymentProvider = {
  id: 'ZAIN',

  async createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult> {
    if (providerDemoEnabled('ZAIN')) {
      return createDemoCheckout('ZAIN', input);
    }
    try {
      if (preferV2() || hasV2Credentials(input.credentials)) {
        try {
          return await createPaymentV2(input);
        } catch (err) {
          // If platform v2 is configured, do not silently fall back to legacy.
          if (preferV2()) throw err;
        }
      }
      return await createPaymentLegacy(input);
    } catch (err: any) {
      // Test/UAT often hangs or rejects — keep buyer checkout working with local
      // demo pay surface instead of Cloudflare origin 502 after ~30s.
      if (zainEnvIsTest()) {
        console.warn(
          '[zain] sandbox provider failed; using demo checkout:',
          String(err?.message || err).slice(0, 240)
        );
        return createDemoCheckout('ZAIN', input);
      }
      throw err;
    }
  },

  async getStatus(externalPaymentId, credentials) {
    if (providerDemoEnabled('ZAIN')) {
      return getDemoCheckoutStatus('ZAIN', externalPaymentId);
    }
    if (preferV2() || hasV2Credentials(credentials)) {
      try {
        return await getStatusV2(externalPaymentId, credentials);
      } catch {
        return { status: 'PENDING' };
      }
    }
    void credentials;
    void externalPaymentId;
    return { status: 'PENDING' };
  }
};

function mapStatusString(raw: string): ProviderStatus {
  const st = String(raw || '').toLowerCase();
  if (
    st === 'success' ||
    st === 'completed' ||
    st === 'paid' ||
    st === 'successful'
  ) {
    return 'PAID';
  }
  if (st === 'failed' || st === 'fail' || st === 'cancel' || st === 'cancelled') {
    return 'FAILED';
  }
  if (st === 'expired') return 'EXPIRED';
  return 'PENDING';
}

export function verifyZainRedirectToken(
  token: string,
  secret: string
): {
  status: ProviderStatus;
  orderId?: string;
  amountIqd?: number;
  transactionId?: string;
  verified: boolean;
} {
  const secrets = [
    secret,
    String(ENV.ZAINCASH_API_KEY || '').trim(),
    String(ENV.ZAINCASH_CLIENT_SECRET || '').trim(),
    String(ENV.ZAINCASH_SECRET || '').trim()
  ].filter(Boolean);

  let payload: any = null;
  let verified = false;
  for (const key of secrets) {
    try {
      payload = jwt.verify(token, key);
      verified = true;
      break;
    } catch {
      // try next
    }
  }
  if (!payload) {
    // Ids from an unsigned token can find the row. Status and amount cannot.
    payload = jwt.decode(token);
    verified = false;
  }
  if (!payload || typeof payload !== 'object') {
    throw new Error('Invalid ZainCash token');
  }

  // API v2 event shape: { data: { currentStatus, orderId, transactionId, amount } }
  const data = (payload.data && typeof payload.data === 'object'
    ? payload.data
    : payload) as Record<string, any>;
  const amountObj =
    data.amount && typeof data.amount === 'object' ? data.amount : null;
  const statusRaw =
    data.currentStatus || data.status || data.msg || payload.status || '';
  const orderId = String(data.orderId || data.orderid || payload.orderId || '').trim() || undefined;
  const transactionId = String(
    data.transactionId || data.id || payload.id || ''
  ).trim() || undefined;
  if (!verified) {
    return {
      status: 'PENDING',
      orderId,
      transactionId,
      verified: false
    };
  }
  return {
    status: mapStatusString(String(statusRaw)),
    orderId,
    amountIqd:
      amountObj?.value != null
        ? toIntegerIqd(amountObj.value)
        : data.amount != null && typeof data.amount !== 'object'
          ? toIntegerIqd(data.amount)
          : undefined,
    transactionId,
    verified
  };
}
