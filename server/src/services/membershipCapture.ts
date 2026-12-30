/** Statuses that may still become PAID after the provider reports a capture. */
export function membershipPaymentCanCapture(status: unknown): boolean {
  const st = String(status || '').trim().toUpperCase();
  return st === 'PENDING' || st === 'FAILED' || st === 'EXPIRED' || st === 'CANCELLED';
}
