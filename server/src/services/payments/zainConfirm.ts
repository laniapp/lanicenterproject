import type { ProviderStatus } from './types.js';

/** Payment id stored when checkout created the ZainCash transaction. */
export function storedZainPaymentId(row: {
  externalPaymentId?: string | null;
  paymentMeta?: unknown;
}): string {
  const direct = String(row.externalPaymentId || '').trim();
  if (direct) return direct;
  return providerPaymentId(row.paymentMeta);
}

function providerPaymentId(meta: unknown): string {
  if (!meta || typeof meta !== 'object' || Array.isArray(meta)) return '';
  if (!('providerPaymentId' in meta)) return '';
  const value = meta.providerPaymentId;
  return typeof value === 'string' ? value.trim() : '';
}

/**
 * Id to ask ZainCash about.
 * An unsigned redirect is inquired on the id this row already stored.
 * It must not follow a transaction id taken from the token.
 */
export function zainInquiryId(input: {
  tokenVerified: boolean;
  storedPaymentId: string;
  claimedPaymentId: string;
}): string {
  const stored = input.storedPaymentId.trim();
  const claimed = input.claimedPaymentId.trim();
  if (!input.tokenVerified) return stored;
  if (stored) return stored;
  return claimed;
}

/**
 * Decide whether this callback may mark the row paid or cancel it.
 * Inquiry counts only when it was for this row's payment.
 * A signed token can finish a legacy payment whose inquiry stays pending.
 * An unsigned token cannot.
 */
export function resolveZainCallback(input: {
  tokenVerified: boolean;
  tokenStatus: ProviderStatus;
  tokenAmountIqd?: number;
  storedPaymentId: string;
  claimedPaymentId: string;
  inquiredPaymentId: string;
  inquired: ProviderStatus | null;
  inquiredAmountIqd?: number;
}): { status: ProviderStatus; amountIqd?: number } {
  const stored = input.storedPaymentId.trim();
  const claimed = input.claimedPaymentId.trim();
  const inquiredId = input.inquiredPaymentId.trim();
  const inquiryIsThisRow =
    (stored.length > 0 && inquiredId === stored) ||
    (stored.length === 0 &&
      input.tokenVerified &&
      inquiredId.length > 0 &&
      inquiredId === claimed);

  let status: ProviderStatus = 'PENDING';
  if (
    inquiryIsThisRow &&
    (input.inquired === 'PAID' || input.inquired === 'FAILED' || input.inquired === 'EXPIRED')
  ) {
    status = input.inquired;
  } else if (input.tokenVerified) {
    status = input.tokenStatus;
  }

  if (status !== 'PAID') return { status };
  if (
    inquiryIsThisRow &&
    input.inquired === 'PAID' &&
    input.inquiredAmountIqd != null
  ) {
    return { status, amountIqd: input.inquiredAmountIqd };
  }
  if (input.tokenVerified && input.tokenAmountIqd != null) {
    return { status, amountIqd: input.tokenAmountIqd };
  }
  return { status };
}
