/**
 * Wallet checkout must claim a limited coupon before the buyer is debited.
 * Claiming afterwards deletes the order when the coupon is exhausted and leaves the debit in place.
 */

export type WalletChargeResult = { ok: true } | { ok: false; errorKey: string };

export async function runWalletCharge(opts: {
  couponId?: string | null;
  claimCoupon: (couponId: string) => Promise<{ ok: boolean }>;
  releaseCoupon: (couponId: string) => Promise<void>;
  settle: () => Promise<{ ok: true } | { ok: false; errorKey: string }>;
}): Promise<WalletChargeResult> {
  const couponId = String(opts.couponId || '').trim();
  if (couponId) {
    const burned = await opts.claimCoupon(couponId);
    if (!burned.ok) return { ok: false, errorKey: 'err_coupon_exhausted' };
  }

  try {
    const settled = await opts.settle();
    if (!settled.ok) {
      if (couponId) await opts.releaseCoupon(couponId);
      return { ok: false, errorKey: settled.errorKey || 'err_wallet_short' };
    }
    return { ok: true };
  } catch (err) {
    if (couponId) await opts.releaseCoupon(couponId);
    throw err;
  }
}
