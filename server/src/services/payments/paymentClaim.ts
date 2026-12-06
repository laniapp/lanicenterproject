/**
 * One order can be confirmed twice at once: the buyer app polls payment
 * status while the provider webhook arrives, and both wait on the provider
 * before either writes PAID. Stock and the seller credit run only for the
 * update that actually changed the row.
 */
export type PaidClaim =
  | { ok: true; already: false }
  | { ok: true; already: true }
  | { ok: false; reason: string };

export function resolvePaidClaim(
  count: unknown,
  statusAfter: string | null | undefined
): PaidClaim {
  if (Number(count) === 1) return { ok: true, already: false };
  if (String(statusAfter || '') === 'PAID') return { ok: true, already: true };
  return { ok: false, reason: `status_${statusAfter || 'unknown'}` };
}
