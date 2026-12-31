import { isOnlineMethod } from './onlineMethod.js';

/**
 * A provider capture may still be applied after the buyer cancelled.
 * FAILED stays payable: a declined attempt can be confirmed later.
 * CANCELLED and EXPIRED are payable only for online methods, where the hold
 * was released and the provider payment can still complete.
 */
export function providerPaymentApplies(method: string, paymentStatus: string): boolean {
  const status = String(paymentStatus || '').toUpperCase();
  if (status === 'PENDING' || status === 'FAILED') return true;
  return (status === 'CANCELLED' || status === 'EXPIRED') && isOnlineMethod(method);
}

/** True when this order already gave back its soft reservation. */
export function holdAlreadyReleased(paymentStatus: string): boolean {
  const status = String(paymentStatus || '').toUpperCase();
  return status === 'CANCELLED' || status === 'FAILED' || status === 'EXPIRED';
}

/** Buyer poll should still ask the provider after the local hold closed. */
export function onlinePaymentPollConfirms(paymentStatus: string): boolean {
  const status = String(paymentStatus || '').toUpperCase();
  return status === 'PENDING' || status === 'FAILED' || status === 'EXPIRED';
}
