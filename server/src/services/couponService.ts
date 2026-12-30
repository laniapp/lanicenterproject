// File: server/src/services/couponService.ts
import { prisma } from '../db.js';
import { toIntegerIqd } from './payments/iqd.js';

export type CouponQuote = {
  couponId: string;
  code: string;
  type: 'PERCENT' | 'FIXED_IQD';
  value: number;
  discountIqd: number;
  subtotalIqd: number;
  totalIqd: number;
};

function normalizeCode(raw: unknown): string {
  return String(raw || '')
    .trim()
    .toUpperCase()
    .replace(/\s+/g, '');
}

export async function quoteCoupon(opts: {
  sellerId: string;
  code: string;
  subtotalIqd: number;
}): Promise<{ ok: true; quote: CouponQuote } | { ok: false; errorKey: string; error: string }> {
  const code = normalizeCode(opts.code);
  if (code.length < 2) {
    return { ok: false, errorKey: 'err_coupon_invalid', error: 'Enter a coupon code.' };
  }
  const subtotal = toIntegerIqd(opts.subtotalIqd);
  // Prefer seller coupon; fall back to platform-funded (sellerId null).
  let coupon =
    (await (prisma as any).coupon.findUnique({
      where: { sellerId_code: { sellerId: opts.sellerId, code } }
    }).catch(() => null)) ||
    (await (prisma as any).coupon.findFirst({
      where: { sellerId: null, code, isActive: true, fundedBy: 'PLATFORM' }
    }).catch(() => null));
  if (!coupon || !coupon.isActive) {
    return { ok: false, errorKey: 'err_coupon_invalid', error: 'Coupon not found or inactive.' };
  }
  const now = Date.now();
  if (coupon.startsAt && new Date(coupon.startsAt).getTime() > now) {
    return { ok: false, errorKey: 'err_coupon_not_started', error: 'Coupon is not active yet.' };
  }
  if (coupon.endsAt && new Date(coupon.endsAt).getTime() < now) {
    return { ok: false, errorKey: 'err_coupon_expired', error: 'Coupon has expired.' };
  }
  if (coupon.maxUses != null && Number(coupon.usedCount || 0) >= Number(coupon.maxUses)) {
    return { ok: false, errorKey: 'err_coupon_exhausted', error: 'Coupon usage limit reached.' };
  }
  const minOrder = toIntegerIqd(coupon.minOrderIqd || 0);
  if (subtotal < minOrder) {
    return {
      ok: false,
      errorKey: 'err_coupon_min_order',
      error: `Minimum order is ${minOrder} IQD for this coupon.`
    };
  }

  const type = String(coupon.type || '').toUpperCase() === 'PERCENT' ? 'PERCENT' : 'FIXED_IQD';
  const value = Math.max(0, Number(coupon.value) || 0);
  let discount = 0;
  if (type === 'PERCENT') {
    discount = Math.floor((subtotal * Math.min(100, value)) / 100);
  } else {
    discount = Math.min(subtotal, toIntegerIqd(value));
  }
  discount = Math.max(0, Math.min(subtotal, toIntegerIqd(discount)));
  const total = Math.max(0, subtotal - discount);

  return {
    ok: true,
    quote: {
      couponId: coupon.id,
      code: coupon.code,
      type,
      value,
      discountIqd: discount,
      subtotalIqd: subtotal,
      totalIqd: total
    }
  };
}

export async function incrementCouponUse(couponId: string): Promise<{ ok: boolean; reason?: string }> {
  const id = String(couponId || '').trim();
  if (!id) return { ok: false, reason: 'missing_id' };
  // Atomic: only increment when under maxUses (null = unlimited).
  const result = await prisma.$executeRaw`
    UPDATE coupons
    SET "usedCount" = "usedCount" + 1
    WHERE id = ${id}
      AND "isActive" = true
      AND ("maxUses" IS NULL OR "usedCount" < "maxUses")
  `;
  if (!result || Number(result) < 1) {
    return { ok: false, reason: 'exhausted_or_missing' };
  }
  return { ok: true };
}

/** Give back one claim when wallet checkout stops before the order is paid. */
export async function releaseCouponUse(couponId: string): Promise<void> {
  const id = String(couponId || '').trim();
  if (!id) return;
  await prisma.$executeRaw`
    UPDATE coupons
    SET "usedCount" = GREATEST(0, "usedCount" - 1)
    WHERE id = ${id}
      AND "usedCount" > 0
  `;
}
