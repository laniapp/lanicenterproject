/**
 * Paid entitlement checks — Market Plus, listing promotions, badges.
 */
import { prisma } from '../db.js';
import { paidMembershipPlans, storedMembershipPlan } from './membershipPlan.js';
import { activeBuyerPlus, getPlatformSettingNumber, PROMO_KINDS, type PromoKind } from './promotions.js';

export type EntitlementKind =
  | 'market_plus'
  | PromoKind
  | 'badge_verified'
  | 'badge_fast';

export async function hasBuyerMarketPlus(buyerId: string | null | undefined): Promise<boolean> {
  return activeBuyerPlus(buyerId);
}

export async function assertBuyerMarketPlus(buyerId: string | null | undefined): Promise<void> {
  const ok = await activeBuyerPlus(buyerId);
  if (!ok) {
    throw Object.assign(new Error('Market Plus is required for this benefit'), {
      status: 403,
      errorKey: 'err_market_plus_required'
    });
  }
}

async function sellerHasBadge(
  sellerId: string,
  badge: 'verified' | 'fast'
): Promise<boolean> {
  const flagKey =
    badge === 'fast' ? `seller:${sellerId}:publicFastShip` : `seller:${sellerId}:publicVerified`;
  const untilKey = `${flagKey}Until`;
  const rows = await prisma.setting.findMany({
    where: { key: { in: [flagKey, untilKey] } }
  });
  const map = new Map(rows.map((r) => [r.key, r.value]));
  if (String(map.get(flagKey) || '').toLowerCase() !== 'true') return false;
  const untilRaw = String(map.get(untilKey) || '').trim();
  if (!untilRaw) return true; // legacy boolean without expiry
  const until = new Date(untilRaw);
  if (Number.isNaN(until.getTime())) return true;
  return until.getTime() >= Date.now();
}

/**
 * Hard gate for paid benefits. Soft benefits (e.g. free ship) use has* helpers instead.
 */
export async function assertEntitlement(opts: {
  kind: EntitlementKind;
  buyerId?: string | null;
  sellerId?: string | null;
  productId?: string | null;
}): Promise<void> {
  const kind = opts.kind;
  if (kind === 'market_plus') {
    await assertBuyerMarketPlus(opts.buyerId);
    return;
  }
  if (kind === 'badge_verified' || kind === 'badge_fast') {
    const sid = String(opts.sellerId || '').trim();
    if (!sid) {
      throw Object.assign(new Error('Seller required'), { status: 400, errorKey: 'err_seller_required' });
    }
    const ok = await sellerHasBadge(sid, kind === 'badge_fast' ? 'fast' : 'verified');
    if (!ok) {
      throw Object.assign(new Error('Badge entitlement required'), {
        status: 403,
        errorKey: 'err_badge_required'
      });
    }
    return;
  }
  const sid = String(opts.sellerId || '').trim();
  if (!sid || !PROMO_KINDS.includes(kind as PromoKind)) {
    throw Object.assign(new Error('Unknown entitlement'), { status: 400, errorKey: 'err_entitlement' });
  }
  const now = new Date();
  const where: any = {
    sellerId: sid,
    kind,
    isActive: true,
    startsAt: { lte: now },
    endsAt: { gte: now }
  };
  if (opts.productId) where.productId = opts.productId;
  const row = await (prisma as any).listingPromotion.findFirst({ where });
  if (!row) {
    throw Object.assign(new Error('Promotion entitlement required'), {
      status: 403,
      errorKey: 'err_promo_required'
    });
  }
}

/** Refuse purchase if seller already has an active promo of the same kind on the same product (or global hero). */
export async function assertCanPurchasePromotion(opts: {
  sellerId: string;
  kind: string;
  productId?: string | null;
}): Promise<void> {
  const kind = String(opts.kind || '').toUpperCase() as PromoKind;
  if (!PROMO_KINDS.includes(kind)) {
    throw Object.assign(new Error('Unknown promotion kind'), {
      status: 400,
      errorKey: 'err_promo_kind'
    });
  }
  const now = new Date();

  if (kind === 'HERO_BANNER') {
    const maxSlots = await getPlatformSettingNumber('platform:heroSlotMax', 3);
    const activeHero = await (prisma as any).listingPromotion.count({
      where: {
        kind: 'HERO_BANNER',
        isActive: true,
        startsAt: { lte: now },
        endsAt: { gte: now }
      }
    });
    if (activeHero >= maxSlots) {
      throw Object.assign(new Error('Hero banner slots are full'), {
        status: 409,
        errorKey: 'err_promo_slot_full'
      });
    }
  }

  const where: any = {
    sellerId: opts.sellerId,
    kind,
    isActive: true,
    startsAt: { lte: now },
    endsAt: { gte: now }
  };
  if (opts.productId) {
    where.productId = opts.productId;
  } else if (kind !== 'HERO_BANNER' && kind !== 'CITY_BOOST') {
    // No product — still block duplicate seller-level same kind when product-less
    where.productId = null;
  }

  const existing = await (prisma as any).listingPromotion.findFirst({ where });
  if (existing) {
    throw Object.assign(
      new Error('An active promotion of this kind already exists. Wait until it ends or extend later.'),
      { status: 409, errorKey: 'err_promo_already_active' }
    );
  }
}

export async function getBuyerPaidStatus(buyerId: string) {
  const now = new Date();
  const membership = await (prisma as any).buyerMembership.findFirst({
    where: { buyerId, plan: { in: paidMembershipPlans() }, isActive: true, endsAt: { gte: now } },
    orderBy: { endsAt: 'desc' }
  });
  const endsAt = membership?.endsAt ? new Date(membership.endsAt) : null;
  const remainingMs = endsAt ? Math.max(0, endsAt.getTime() - now.getTime()) : 0;
  const plan = storedMembershipPlan(membership?.plan) ?? (membership ? 'PLUS' : null);
  return {
    marketPlus: {
      active: Boolean(membership),
      plan,
      endsAt: endsAt?.toISOString() || null,
      remainingDays: membership ? Math.ceil(remainingMs / 86400_000) : 0,
      amountIqd: membership ? Number(membership.amountIqd) || 0 : 0
    }
  };
}

export async function getSellerPaidStatus(sellerId: string) {
  const now = new Date();
  const promos = await (prisma as any).listingPromotion.findMany({
    where: {
      sellerId,
      isActive: true,
      startsAt: { lte: now },
      endsAt: { gte: now }
    },
    orderBy: { endsAt: 'asc' },
    take: 50
  });
  const verified = await prisma.setting.findUnique({
    where: { key: `seller:${sellerId}:publicVerified` }
  });
  const fast = await prisma.setting.findUnique({
    where: { key: `seller:${sellerId}:publicFastShip` }
  });
  const verifiedUntil = await prisma.setting.findUnique({
    where: { key: `seller:${sellerId}:publicVerifiedUntil` }
  });
  const fastUntil = await prisma.setting.findUnique({
    where: { key: `seller:${sellerId}:publicFastShipUntil` }
  });
  const badgeRemainingDays = (untilRaw: string | null | undefined) => {
    if (!untilRaw) return null;
    const t = new Date(untilRaw).getTime();
    if (!Number.isFinite(t)) return null;
    return Math.max(0, Math.ceil((t - now.getTime()) / 86400_000));
  };
  return {
    badges: {
      verified: String(verified?.value || '').toLowerCase() === 'true',
      fast: String(fast?.value || '').toLowerCase() === 'true',
      verifiedEndsAt: verifiedUntil?.value || null,
      fastEndsAt: fastUntil?.value || null,
      verifiedRemainingDays: badgeRemainingDays(verifiedUntil?.value),
      fastRemainingDays: badgeRemainingDays(fastUntil?.value)
    },
    activePromotions: (promos || []).map((p: any) => {
      const endsAt = new Date(p.endsAt);
      return {
        id: p.id,
        kind: p.kind,
        productId: p.productId,
        endsAt: endsAt.toISOString(),
        remainingHours: Math.max(0, Math.ceil((endsAt.getTime() - now.getTime()) / 3600_000))
      };
    })
  };
}
