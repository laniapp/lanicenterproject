// File: server/src/services/payments/providers/fastpay.ts
import { ENV } from '../../../config/env.js';
import { createDemoCheckout, getDemoCheckoutStatus } from '../demoStore.js';
import { providerDemoEnabled } from '../demoMode.js';
import { toIntegerIqd } from '../iqd.js';
import type {
  CreatePaymentInput,
  CreatePaymentResult,
  PaymentProvider,
  ProviderStatus
} from '../types.js';

const fastpayBase = () =>
  ENV.FASTPAY_ENV === 'production'
    ? 'https://apigw-merchant.fast-pay.iq'
    : 'https://staging-apigw-merchant.fast-pay.iq';

const initiateUrl = () => {
  const raw = String(ENV.FASTPAY_INIT_URL || '').trim();
  if (raw) return raw;
  return `${fastpayBase()}/api/v1/public/pgw/payment/initiation`;
};

const validateUrl = () => {
  const raw = String(ENV.FASTPAY_VALIDATE_URL || '').trim();
  if (raw) return raw;
  return `${fastpayBase()}/api/v1/public/pgw/payment/validate`;
};

export const fastpayProvider: PaymentProvider = {
  id: 'FASTPAY',

  async createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult> {
    if (providerDemoEnabled('FASTPAY')) {
      return createDemoCheckout('FASTPAY', input);
    }
    const amount = toIntegerIqd(input.amountIqd);
    try {
      const res = await fetch(initiateUrl(), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify({
          store_id: input.credentials.accountId,
          store_password: input.credentials.apiKey,
          order_id: input.orderId,
          bill_amount: amount,
          currency: 'IQD',
          cart: JSON.stringify([
            {
              name: input.description.slice(0, 80),
              qty: 1,
              unit_price: amount
            }
          ])
        })
      });
      const data: any = await res.json().catch(() => ({}));
      const code = Number(data?.code);
      if (!res.ok || (Number.isFinite(code) && code !== 200)) {
        const msg = Array.isArray(data?.messages)
          ? data.messages.join('; ')
          : String(data?.message || data?.messages || 'FastPay initiation failed');
        throw new Error(`FastPay initiate failed: ${msg}`.slice(0, 280));
      }
      const redirect =
        data?.data?.redirect_uri ||
        data?.data?.redirect_url ||
        data?.redirect_uri ||
        data?.redirect_url ||
        null;
      const txId =
        data?.data?.gw_transaction_id ||
        data?.gw_transaction_id ||
        data?.data?.transaction_id ||
        input.orderId;
      if (!redirect) {
        throw new Error('FastPay initiate succeeded but returned no redirect URL.');
      }
      return {
        externalPaymentId: String(txId),
        payUrl: redirect,
        validUntil: new Date(Date.now() + 15 * 60 * 1000).toISOString(),
        raw: data
      };
    } catch (err) {
      if (ENV.FASTPAY_ENV !== 'production') {
        return createDemoCheckout('FASTPAY', input);
      }
      throw err;
    }
  },

  async getStatus(externalPaymentId, credentials) {
    if (providerDemoEnabled('FASTPAY')) {
      return getDemoCheckoutStatus('FASTPAY', externalPaymentId);
    }
    // Validate by merchant order id (we store orderId as external when needed)
    const res = await fetch(validateUrl(), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({
        store_id: credentials.accountId,
        store_password: credentials.apiKey,
        order_id: externalPaymentId,
        merchant_order_id: externalPaymentId
      })
    });
    const data: any = await res.json().catch(() => ({}));
    if (!res.ok) {
      return { status: 'PENDING' };
    }
    const statusRaw = String(
      data?.data?.status || data?.status || data?.data?.transaction_status || ''
    ).toLowerCase();
    let status: ProviderStatus = 'PENDING';
    if (statusRaw === 'success' || statusRaw === 'paid' || statusRaw === 'successful') {
      status = 'PAID';
    } else if (statusRaw === 'failed' || statusRaw === 'cancelled' || statusRaw === 'canceled') {
      status = 'FAILED';
    }
    const amountIqd =
      data?.data?.received_amount != null
        ? toIntegerIqd(data.data.received_amount)
        : data?.received_amount != null
          ? toIntegerIqd(data.received_amount)
          : undefined;
    return { status, amountIqd };
  }
};
