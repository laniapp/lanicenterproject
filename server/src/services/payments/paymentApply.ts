import { isOnlineMethod } from './onlineMethod.js';

/**
 * A provider capture may still be applied after the buyer cancelled.
 * FAILED stays payable: a declined attempt can be confirmed later.
 * CANCELLED is payable only for online methods, where the hold was released
 * and the provider payment can still complete.
 */
export function providerPaymentApplies(method: string, paymentStatus: string): boolean {
  const status = String(paymentStatus || '').toUpperCase();
  if (status === 'PENDING' || status === 'FAILED') return true;
  return status === 'CANCELLED' && isOnlineMethod(method);
}

/** True when this order already gave back its soft reservation. */
export function holdAlreadyReleased(paymentStatus: string): boolean {
  return String(paymentStatus || '').toUpperCase() === 'CANCELLED';
}

/**
 * Statuses the paid claim may flip to PAID. Must include every status
 * `providerPaymentApplies` accepts, or a capture after cancel stays unpaid.
 */
export const PAID_CLAIM_STATUSES = ['PENDING', 'FAILED', 'CANCELLED'] as const;
