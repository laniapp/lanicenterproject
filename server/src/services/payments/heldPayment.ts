/**
 * Online checkouts hold stock (or a purchase row) until reservedUntil.
 * The status poll used to cancel that hold before asking the provider,
 * so a payment captured after the hold — or confirmed a moment late —
 * stayed EXPIRED. markOrderPaid / markMembershipPaid only accept PENDING
 * (and FAILED for orders), so the charge could not be applied.
 */

export type HeldPaymentResult = {
  ok: boolean;
  reason?: string;
  already?: boolean;
};

const PROVIDER_ALREADY_PAID = new Set(['amount_mismatch', 'not_found', 'cod_order']);

export function holdWindowClosed(reservedUntil: Date | string | null | undefined): boolean {
  if (!reservedUntil) return false;
  const at = new Date(reservedUntil).getTime();
  return Number.isFinite(at) && at < Date.now();
}

export async function finishHeldPayment<T extends HeldPaymentResult>(opts: {
  windowClosed: boolean;
  /** False when the inquiry itself does not save a provider FAILED/EXPIRED. */
  persistFailure: boolean;
  inquire: () => Promise<T>;
  expire: (next: 'FAILED' | 'EXPIRED') => Promise<void>;
}): Promise<T | { ok: false; reason: 'expired' }> {
  const result = await opts.inquire();
  if (result.ok || !opts.windowClosed) return result;

  const reason = result.reason ?? '';
  // Provider reported PAID and the row was not moved. Do not cancel it.
  if (PROVIDER_ALREADY_PAID.has(reason) || reason.startsWith('status_')) return result;

  if (reason === 'failed' || reason === 'expired') {
    if (!opts.persistFailure) {
      await opts.expire(reason === 'expired' ? 'EXPIRED' : 'FAILED');
    }
    return result;
  }

  await opts.expire('EXPIRED');
  return { ok: false, reason: 'expired' };
}
