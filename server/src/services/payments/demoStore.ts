// File: server/src/services/payments/demoStore.ts
import { randomUUID } from 'crypto';
import { ENV } from '../../config/env.js';
import { toIntegerIqd } from './iqd.js';
import type {
  CreatePaymentInput,
  CreatePaymentResult,
  PaymentMethodId,
  ProviderStatus
} from './types.js';

export type DemoPaymentRow = {
  provider: Exclude<PaymentMethodId, 'COD'>;
  ref: string;
  orderId: string;
  amountIqd: number;
  status: ProviderStatus;
  createdAt: number;
};

const store = new Map<string, DemoPaymentRow>();

function storeKey(provider: string, ref: string): string {
  return `${provider.toUpperCase()}:${ref}`;
}

function publicApiBase(): string {
  return (ENV.API_PUBLIC_URL || ENV.APP_URL || 'http://127.0.0.1:3010').replace(
    /\/$/,
    ''
  );
}

/** FASTPAY + ASIAPAY use order id as merchant reference; others use a UUID. */
export function demoUsesOrderRef(
  provider: Exclude<PaymentMethodId, 'COD'>
): boolean {
  return provider === 'FASTPAY' || provider === 'ASIAPAY';
}

export function demoPayUrl(
  provider: Exclude<PaymentMethodId, 'COD'>,
  ref: string
): string {
  return `${publicApiBase()}/api/payments/demo/${provider.toLowerCase()}/${encodeURIComponent(ref)}`;
}

export function putDemoPayment(row: DemoPaymentRow): void {
  store.set(storeKey(row.provider, row.ref), row);
}

export function getDemoPayment(
  provider: Exclude<PaymentMethodId, 'COD'>,
  ref: string
): DemoPaymentRow | undefined {
  return store.get(storeKey(provider, ref));
}

export function setDemoPaymentStatus(
  provider: Exclude<PaymentMethodId, 'COD'>,
  ref: string,
  status: ProviderStatus
): DemoPaymentRow | undefined {
  const row = getDemoPayment(provider, ref);
  if (!row) return undefined;
  row.status = status;
  putDemoPayment(row);
  return row;
}

export function createDemoCheckout(
  provider: Exclude<PaymentMethodId, 'COD'>,
  input: CreatePaymentInput
): CreatePaymentResult {
  const ref = demoUsesOrderRef(provider) ? input.orderId : randomUUID();
  const amountIqd = toIntegerIqd(input.amountIqd);
  putDemoPayment({
    provider,
    ref,
    orderId: input.orderId,
    amountIqd,
    status: 'PENDING',
    createdAt: Date.now()
  });
  return {
    externalPaymentId: ref,
    payUrl: demoPayUrl(provider, ref),
    validUntil: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
    raw: {
      demo: true,
      provider,
      ref,
      orderId: input.orderId,
      payUrl: demoPayUrl(provider, ref)
    }
  };
}

export function getDemoCheckoutStatus(
  provider: Exclude<PaymentMethodId, 'COD'>,
  ref: string
): { status: ProviderStatus; amountIqd?: number } {
  const row = getDemoPayment(provider, ref);
  if (!row) return { status: 'PENDING' };
  return { status: row.status, amountIqd: row.amountIqd };
}
