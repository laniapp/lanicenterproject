// File: server/src/services/payments/providers/fib.ts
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

const baseUrl = () => {
  const raw = String(ENV.FIB_API_BASE || OFFICIAL_SANDBOX.FIB.apiBase).trim();
  if (!raw) throw new Error('FIB_API_BASE is not configured in server/.env');
  return raw.replace(/\/$/, '');
};

const tokenUrl = () =>
  `${baseUrl()}/auth/realms/fib-online-shop/protocol/openid-connect/token`;

async function getAccessToken(credentials: ProviderCredentials): Promise<string> {
  const body = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: credentials.accountId,
    client_secret: credentials.apiKey
  });
  const res = await fetch(tokenUrl(), {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body
  });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`FIB auth failed (${res.status}): ${text.slice(0, 200)}`);
  }
  const data: any = await res.json();
  if (!data?.access_token) throw new Error('FIB auth did not return access_token.');
  return String(data.access_token);
}

export const fibProvider: PaymentProvider = {
  id: 'FIB',

  async createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult> {
    if (providerDemoEnabled('FIB')) {
      return createDemoCheckout('FIB', input);
    }
    const token = await getAccessToken(input.credentials);
    const amount = toIntegerIqd(input.amountIqd);
    const res = await fetch(`${baseUrl()}/protected/v1/payments`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        monetaryValue: { amount: String(amount), currency: 'IQD' },
        statusCallbackUrl: input.callbackUrl,
        description: String(input.description || '').slice(0, 50)
      })
    });
    if (!res.ok && res.status !== 202) {
      const text = await res.text();
      throw new Error(`FIB create payment failed (${res.status}): ${text.slice(0, 240)}`);
    }
    const data: any = await res.json();
    return {
      externalPaymentId: String(data.paymentId),
      qrCode: data.qrCode || null,
      readableCode: data.readableCode || null,
      personalAppLink: data.personalAppLink || null,
      payUrl: data.personalAppLink || data.businessAppLink || null,
      validUntil: data.validUntil || null,
      raw: data
    };
  },

  async getStatus(externalPaymentId, credentials) {
    if (providerDemoEnabled('FIB')) {
      return getDemoCheckoutStatus('FIB', externalPaymentId);
    }
    const token = await getAccessToken(credentials);
    const res = await fetch(
      `${baseUrl()}/protected/v1/payments/${encodeURIComponent(externalPaymentId)}/status`,
      { headers: { Authorization: `Bearer ${token}` } }
    );
    if (!res.ok) {
      throw new Error(`FIB status failed (${res.status})`);
    }
    const data: any = await res.json();
    const st = String(data.status || '').toUpperCase();
    let status: ProviderStatus = 'PENDING';
    if (st === 'PAID') status = 'PAID';
    else if (st === 'FAILED' || st === 'DECLINED' || st === 'CANCELLED') status = 'FAILED';
    else if (st === 'EXPIRED') status = 'EXPIRED';
    return {
      status,
      amountIqd: data?.monetaryValue?.amount ? Number(data.monetaryValue.amount) : undefined
    };
  }
};
