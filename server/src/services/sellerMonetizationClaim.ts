export type SellerMonetizationClaim =
  | { ok: true; already: false }
  | { ok: true; already: true }
  | { ok: false; reason: string };

/**
 * The purchase-status poll and the provider webhook can both hear PAID
 * before either writes the row. Only the update that changed PENDING
 * grants the promo or badge.
 */
export function resolveSellerMonetizationClaim(
  count: unknown,
  statusAfter: string | null | undefined
): SellerMonetizationClaim {
  if (Number(count) === 1) return { ok: true, already: false };
  if (String(statusAfter || '') === 'PAID') return { ok: true, already: true };
  return { ok: false, reason: `status_${statusAfter || 'unknown'}` };
}

/**
 * Runs `grant` only for the caller that won the PENDING → PAID claim.
 * A second caller that lost the race must not create another promotion.
 */
export async function grantSellerMonetizationOnce<T>(
  claimCount: unknown,
  statusAfter: string | null | undefined,
  grant: () => Promise<T>
): Promise<
  | { ok: true; already: true }
  | { ok: true; already: false; granted: T }
  | { ok: false; reason: string }
> {
  const claim = resolveSellerMonetizationClaim(claimCount, statusAfter);
  if (!claim.ok) return claim;
  if (claim.already) return { ok: true, already: true };
  const granted = await grant();
  return { ok: true, already: false, granted };
}
