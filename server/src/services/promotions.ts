// File: server/src/services/promotions.ts
/**
 * Paid placements + Market Plus helpers.
 * Seller purchases debit WalletLedgerEntry and credit PlatformLedgerEntry.
 */
import { randomUUID } from 'crypto';
import { prisma } from '../db.js';
import { membershipPaymentCanCapture } from './membershipCapture.js';
import { resolveMembershipClaim } from './membershipRenew.js';
import {
  higherMembershipPlan,
  membershipTierForPlanId,
  paidMembershipPlans,
  storedMembershipPlan,
  type PaidMembershipPlan,
} from './membershipPlan.js';
import { grantSellerMonetizationOnce } from './sellerMonetizationClaim.js';

export { membershipPaymentCanCapture };

/** Eastern Arabic-Indic / Persian digits → Western 0-9 for UI prices and plan labels. */
function latinDigits(input: string): string {
  return String(input || '').replace(/[\u0660-\u0669\u06F0-\u06F9]/g, (ch) => {
    const code = ch.charCodeAt(0);
    if (code >= 0x0660 && code <= 0x0669) return String(code - 0x0660);
    return String(code - 0x06f0);
  });
}

export const PROMO_KINDS = [
  'FEED_SPONSORED',
  'SEARCH_SPONSORED',
  'CATEGORY_PIN',
  'HERO_BANNER',
  'DEALS_SLOT',
  'BUMP',
  'VIDEO_FEED',
  'CITY_BOOST'
] as const;

export type PromoKind = (typeof PROMO_KINDS)[number];

export type MarketPlusPlan = {
  id: string;
  days: number;
  priceIqd: number;
  labelEn: string;
  labelCkb: string;
  labelAr: string;
};

/** Monthly and yearly Lani memberships. shop_30 still mirrors the legacy 30-day price. */
const DEFAULT_MARKET_PLUS_PLANS: MarketPlusPlan[] = [
  { id: 'shop_30', days: 30, priceIqd: 12000, labelEn: 'Lani Shop', labelCkb: 'Lani فرۆشگا', labelAr: 'Lani متجر' },
  { id: 'home_30', days: 30, priceIqd: 20000, labelEn: 'Lani Home', labelCkb: 'Lani ماڵ', labelAr: 'Lani بيت' },
  { id: 'care_30', days: 30, priceIqd: 35000, labelEn: 'Lani Care', labelCkb: 'Lani چاودێری', labelAr: 'Lani رعاية' },
  { id: 'shop_365', days: 365, priceIqd: 110000, labelEn: 'Lani Shop', labelCkb: 'Lani فرۆشگا', labelAr: 'Lani متجر' },
  { id: 'home_365', days: 365, priceIqd: 180000, labelEn: 'Lani Home', labelCkb: 'Lani ماڵ', labelAr: 'Lani بيت' },
  { id: 'care_365', days: 365, priceIqd: 300000, labelEn: 'Lani Care', labelCkb: 'Lani چاودێری', labelAr: 'Lani رعاية' }
];

/** Benefit i18n keys the client resolves as `market_plus_benefit_<key>`. */
export const MARKET_PLUS_BENEFIT_KEYS = ['free_shipping', 'early_deals', 'priority_support'] as const;

function parseMarketPlusPlans(raw: unknown, _legacyPriceIqd: number, _legacyDays: number): MarketPlusPlan[] {
  if (typeof raw === 'string' && raw.trim()) {
    try {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length) {
        const plans = parsed
          .map((p: any, idx: number) => {
            const days = Math.max(1, Math.round(Number(p?.days)) || 30);
            return {
              id: String(p?.id || `plus_${idx}`).trim() || `plus_${idx}`,
              days,
              priceIqd: Math.max(0, Math.round(Number(p?.priceIqd)) || 0),
              labelEn: latinDigits(String(p?.labelEn || `${days} days`)),
              labelCkb: latinDigits(String(p?.labelCkb || `${days} ڕۆژ`)),
              labelAr: latinDigits(String(p?.labelAr || `${days} يومًا`))
            };
          })
          .filter((p) => p.id && p.days > 0);
        if (plans.length) return plans;
      }
    } catch {
      /* fall through to defaults */
    }
  }
  return DEFAULT_MARKET_PLUS_PLANS;
}

const PRICE_KEYS: Record<PromoKind, string> = {
  FEED_SPONSORED: 'platform:sponsoredFeedPriceIqd',
  SEARCH_SPONSORED: 'platform:sponsoredSearchPriceIqd',
  CATEGORY_PIN: 'platform:categoryPinPriceIqd',
  HERO_BANNER: 'platform:heroSlotPriceIqd',
  DEALS_SLOT: 'platform:dealsSlotPriceIqd',
  BUMP: 'platform:bumpPriceIqd',
  VIDEO_FEED: 'platform:videoFeedPriceIqd',
  CITY_BOOST: 'platform:cityBoostPriceIqd'
};

const DEFAULT_PRICES: Record<string, number> = {
  'platform:freeShippingThresholdIqd': 150000,
  'platform:marketPlusPriceIqd': 15000,
  'platform:marketPlusDays': 30,
  'platform:verifiedBadgePriceIqd': 50000,
  'platform:fastBadgePriceIqd': 25000,
  'platform:bumpPriceIqd': 10000,
  'platform:heroSlotPriceIqd': 100000,
  'platform:dealsSlotPriceIqd': 40000,
  'platform:sponsoredFeedPriceIqd': 30000,
  'platform:sponsoredSearchPriceIqd': 30000,
  'platform:categoryPinPriceIqd': 35000,
  'platform:videoFeedPriceIqd': 20000,
  'platform:cityBoostPriceIqd': 15000,
  'platform:bnplPartnerFeePercent': 2,
  'platform:bnplDefaultMonths': 10,
  'platform:heroSlotMax': 3,
  'platform:otpDailyLimitIp': 80,
  'platform:otpDailyLimitPhone': 5,
  'platform:otpDailyLimitDevice': 8,
  'platform:emailOtpDailyLimitIp': 80,
  'platform:emailOtpDailyLimitEmail': 12,
  'platform:emailOtpDailyLimitDevice': 10
};

export async function getPlatformSettingNumber(key: string, fallback?: number): Promise<number> {
  const row = await prisma.setting.findUnique({ where: { key } }).catch(() => null);
  const n = Number(row?.value);
  if (Number.isFinite(n)) return n;
  if (fallback != null) return fallback;
  return DEFAULT_PRICES[key] ?? 0;
}

export async function getMonetizationCatalog() {
  const keys = Object.keys(DEFAULT_PRICES).concat([
    'platform:bnplEnabled',
    'platform:marketPlusPlans'
  ]);
  const rows = await prisma.setting.findMany({ where: { key: { in: keys } } }).catch(() => []);
  const map = Object.fromEntries((rows || []).map((r: any) => [r.key, r.value]));
  const num = (k: string) => {
    const n = Number(map[k]);
    return Number.isFinite(n) ? n : DEFAULT_PRICES[k] ?? 0;
  };
  const plans = parseMarketPlusPlans(
    map['platform:marketPlusPlans'],
    num('platform:marketPlusPriceIqd'),
    num('platform:marketPlusDays')
  );
  return {
    freeShippingThresholdIqd: num('platform:freeShippingThresholdIqd'),
    marketPlus: {
      // Legacy fields kept for backward compat — mirror the first (30-day) plan.
      priceIqd: num('platform:marketPlusPriceIqd'),
      days: num('platform:marketPlusDays'),
      refundable: false,
      benefits: [...MARKET_PLUS_BENEFIT_KEYS],
      plans
    },
    prices: {
      verifiedBadgeIqd: num('platform:verifiedBadgePriceIqd'),
      fastBadgeIqd: num('platform:fastBadgePriceIqd'),
      bumpIqd: num('platform:bumpPriceIqd'),
      heroSlotIqd: num('platform:heroSlotPriceIqd'),
      dealsSlotIqd: num('platform:dealsSlotPriceIqd'),
      sponsoredFeedIqd: num('platform:sponsoredFeedPriceIqd'),
      sponsoredSearchIqd: num('platform:sponsoredSearchPriceIqd'),
      categoryPinIqd: num('platform:categoryPinPriceIqd'),
      videoFeedIqd: num('platform:videoFeedPriceIqd'),
      cityBoostIqd: num('platform:cityBoostPriceIqd')
    },
    slots: {
      heroMax: Math.max(1, num('platform:heroSlotMax') || 3)
    },
    otpDailyLimits: {
      ip: Math.max(1, num('platform:otpDailyLimitIp') || 80),
      phone: Math.max(1, num('platform:otpDailyLimitPhone') || 5),
      device: Math.max(1, num('platform:otpDailyLimitDevice') || 8)
    },
    bnpl: {
      enabled: String(map['platform:bnplEnabled'] ?? 'true').toLowerCase() !== 'false',
      partnerFeePercent: num('platform:bnplPartnerFeePercent'),
      defaultMonths: Math.max(1, num('platform:bnplDefaultMonths') || 10)
    }
  };
}

export async function sellerWalletBalanceIqd(sellerId: string): Promise<number> {
  const rows = await (prisma as any).walletLedgerEntry.findMany({
    where: { sellerId },
    select: { direction: true, amountIqd: true }
  });
  let bal = 0;
  for (const r of rows || []) {
    const amt = Number(r.amountIqd) || 0;
    const d = String(r.direction || '').toLowerCase();
    if (d === 'credit') bal += amt;
    else if (d === 'debit') bal -= amt;
  }
  return Math.max(0, Math.round(bal));
}

async function chargeSellerForAd(opts: {
  sellerId: string;
  amountIqd: number;
  kind: string;
  memo: string;
  meta?: Record<string, unknown>;
}): Promise<{ ok: true } | { ok: false; error: string }> {
  const amount = Math.round(Number(opts.amountIqd) || 0);
  if (amount <= 0) return { ok: true };
  const bal = await sellerWalletBalanceIqd(opts.sellerId);
  if (bal < amount) {
    return { ok: false, error: `Insufficient wallet balance (${bal} IQD). Need ${amount} IQD.` };
  }
  const idem = `ad:${opts.sellerId}:${opts.kind}:${randomUUID()}`;
  await prisma.$transaction(async (tx: any) => {
    await tx.walletLedgerEntry.create({
      data: {
        sellerId: opts.sellerId,
        provider: 'lani_ads',
        direction: 'debit',
        amountIqd: amount,
        note: opts.memo
      }
    });
    await tx.platformLedgerEntry.create({
      data: {
        accountType: 'PLATFORM_REVENUE',
        entryType: 'FEE_RETAINED',
        sellerId: opts.sellerId,
        grossIqd: amount,
        feeIqd: amount,
        netIqd: amount,
        idempotencyKey: idem,
        meta: { kind: opts.kind, memo: opts.memo, ...(opts.meta || {}) }
      }
    });
  });
  return { ok: true };
}

export async function quotePromotion(kind: string): Promise<{ kind: string; priceIqd: number; durationHours: number }> {
  const k = String(kind || '').toUpperCase() as PromoKind;
  if (!PROMO_KINDS.includes(k)) {
    throw Object.assign(new Error('Unknown promotion kind'), { status: 400 });
  }
  const priceIqd = await getPlatformSettingNumber(PRICE_KEYS[k]);
  const durationHours = k === 'BUMP' ? 24 : k === 'HERO_BANNER' ? 168 : 72;
  return { kind: k, priceIqd, durationHours };
}

/** Create a ListingPromotion entitlement without charging (wallet already debited or online already paid). */
export async function fulfillPromotion(opts: {
  sellerId: string;
  kind: string;
  productId?: string | null;
  categoryId?: string | null;
  payload?: Record<string, unknown> | null;
  amountIqd?: number;
  durationHours?: number;
}): Promise<any> {
  const quote = await quotePromotion(opts.kind);
  const hours = opts.durationHours ?? quote.durationHours;
  const amountIqd = opts.amountIqd ?? quote.priceIqd;
  const startsAt = new Date();
  const endsAt = new Date(startsAt.getTime() + hours * 3600_000);
  return (prisma as any).listingPromotion.create({
    data: {
      id: randomUUID(),
      sellerId: opts.sellerId,
      productId: opts.productId || null,
      categoryId: opts.categoryId || null,
      kind: quote.kind,
      startsAt,
      endsAt,
      amountIqd,
      priority: quote.kind === 'HERO_BANNER' ? 100 : quote.kind === 'BUMP' ? 50 : 10,
      isActive: true,
      payload: opts.payload || undefined
    }
  });
}

/** Grant verified/fast badge settings without charging. */
export async function fulfillBadge(opts: {
  sellerId: string;
  badge: 'verified' | 'fast';
  amountIqd?: number;
}): Promise<{ ok: true; key: string; priceIqd: number; endsAt: string }> {
  const key =
    opts.badge === 'fast' ? `seller:${opts.sellerId}:publicFastShip` : `seller:${opts.sellerId}:publicVerified`;
  const untilKey = `${key}Until`;
  const priceKey =
    opts.badge === 'fast' ? 'platform:fastBadgePriceIqd' : 'platform:verifiedBadgePriceIqd';
  const priceIqd = opts.amountIqd ?? (await getPlatformSettingNumber(priceKey));
  const days = Math.max(1, await getPlatformSettingNumber('platform:badgeDays', 365));
  const now = Date.now();
  const existingUntil = await prisma.setting.findUnique({ where: { key: untilKey } });
  const prevMs = existingUntil?.value ? new Date(existingUntil.value).getTime() : 0;
  const base = Number.isFinite(prevMs) && prevMs > now ? prevMs : now;
  const endsAt = new Date(base + days * 86400_000).toISOString();
  await prisma.setting.upsert({
    where: { key },
    create: { key, value: 'true' },
    update: { value: 'true' }
  });
  await prisma.setting.upsert({
    where: { key: untilKey },
    create: { key: untilKey, value: endsAt },
    update: { value: endsAt }
  });
  return { ok: true, key, priceIqd, endsAt };
}

export async function purchasePromotion(opts: {
  sellerId: string;
  kind: string;
  productId?: string | null;
  categoryId?: string | null;
  payload?: Record<string, unknown> | null;
  days?: number;
}): Promise<any> {
  const result = await startSellerMonetizationPurchase({
    sellerId: opts.sellerId,
    skuType: 'PROMO',
    skuId: opts.kind,
    productId: opts.productId,
    categoryId: opts.categoryId,
    payload: opts.payload,
    paymentMethod: 'WALLET'
  });
  if (!result.ok) {
    throw Object.assign(new Error(result.error || 'Purchase failed'), { status: result.status || 500 });
  }
  return result.promotion;
}

export async function purchaseBadge(opts: {
  sellerId: string;
  badge: 'verified' | 'fast';
}): Promise<{ ok: true; key: string; priceIqd: number; endsAt: string }> {
  const result = await startSellerMonetizationPurchase({
    sellerId: opts.sellerId,
    skuType: 'BADGE',
    skuId: opts.badge,
    paymentMethod: 'WALLET'
  });
  if (!result.ok) {
    throw Object.assign(new Error(result.error || 'Badge purchase failed'), { status: result.status || 500 });
  }
  return result.badge as { ok: true; key: string; priceIqd: number; endsAt: string };
}

async function resolveSellerMonetizationQuote(opts: {
  skuType: string;
  skuId: string;
}): Promise<{ skuType: 'PROMO' | 'BADGE'; skuId: string; amountIqd: number; durationHours: number | null }> {
  const skuType = String(opts.skuType || '').toUpperCase();
  if (skuType === 'PROMO') {
    const quote = await quotePromotion(opts.skuId);
    return {
      skuType: 'PROMO',
      skuId: quote.kind,
      amountIqd: quote.priceIqd,
      durationHours: quote.durationHours
    };
  }
  if (skuType === 'BADGE') {
    const badge = String(opts.skuId || '').toLowerCase() === 'fast' ? 'fast' : 'verified';
    const priceKey = badge === 'fast' ? 'platform:fastBadgePriceIqd' : 'platform:verifiedBadgePriceIqd';
    const amountIqd = await getPlatformSettingNumber(priceKey);
    const days = Math.max(1, await getPlatformSettingNumber('platform:badgeDays', 365));
    return {
      skuType: 'BADGE',
      skuId: badge,
      amountIqd,
      durationHours: days * 24
    };
  }
  throw Object.assign(new Error('Unknown monetization skuType'), { status: 400 });
}

/**
 * Unified seller promo/badge checkout: WALLET charges + fulfills immediately;
 * online methods create a PENDING SellerMonetizationPurchase and start provider payment.
 */
export async function startSellerMonetizationPurchase(opts: {
  sellerId: string;
  skuType: 'PROMO' | 'BADGE' | string;
  skuId: string;
  productId?: string | null;
  categoryId?: string | null;
  payload?: Record<string, unknown> | null;
  paymentMethod?: string;
  /** SuperQi: defer provider create until in-app card charge (Flutter). */
  qiInAppCard?: boolean;
}): Promise<
  | {
      ok: true;
      purchase: any;
      promotion?: any;
      badge?: { ok: true; key: string; priceIqd: number; endsAt: string };
      payment?: any;
    }
  | { ok: false; error: string; status?: number; errorKey?: string; purchase?: any }
> {
  const {
    credentialsFor,
    getProvider,
    isOnlineMethod,
    loadOrgSettingsMap,
    paymentCallbackUrl
  } = await import('./payments/index.js');
  const { resolveStorefrontOrgId } = await import('./storefrontOrg.js');

  const method = String(opts.paymentMethod || 'WALLET').toUpperCase();
  const qiInAppCard = method === 'QI' && opts.qiInAppCard === true;
  const quote = await resolveSellerMonetizationQuote({
    skuType: opts.skuType,
    skuId: opts.skuId
  });

  if (quote.skuType === 'PROMO') {
    const { assertCanPurchasePromotion } = await import('./entitlements.js');
    await assertCanPurchasePromotion({
      sellerId: opts.sellerId,
      kind: quote.skuId,
      productId: opts.productId
    });
  }

  const existingPending = await (prisma as any).sellerMonetizationPurchase.findFirst({
    where: { sellerId: opts.sellerId, paymentStatus: 'PENDING' },
    orderBy: { createdAt: 'desc' }
  });
  if (existingPending && method !== 'WALLET') {
    return {
      ok: false,
      error: 'You already have a pending promotion payment. Restore or wait for it to expire.',
      status: 409,
      errorKey: 'err_seller_monetization_pending',
      purchase: existingPending
    };
  }

  if (method === 'WALLET') {
    const charged = await chargeSellerForAd({
      sellerId: opts.sellerId,
      amountIqd: quote.amountIqd,
      kind: quote.skuType === 'PROMO' ? quote.skuId : quote.skuId === 'fast' ? 'BADGE_FAST' : 'BADGE_VERIFIED',
      memo:
        quote.skuType === 'PROMO'
          ? `Promotion ${quote.skuId} (${quote.durationHours}h)`
          : `Purchase ${quote.skuId} badge (${Math.round((quote.durationHours || 0) / 24)}d)`,
      meta: { productId: opts.productId, categoryId: opts.categoryId }
    });
    if (!charged.ok) {
      return { ok: false, error: charged.error, status: 402, errorKey: 'err_wallet_insufficient' };
    }

    let promotion: any;
    let badge: { ok: true; key: string; priceIqd: number; endsAt: string } | undefined;
    if (quote.skuType === 'PROMO') {
      promotion = await fulfillPromotion({
        sellerId: opts.sellerId,
        kind: quote.skuId,
        productId: opts.productId,
        categoryId: opts.categoryId,
        payload: opts.payload,
        amountIqd: quote.amountIqd,
        durationHours: quote.durationHours ?? undefined
      });
    } else {
      badge = await fulfillBadge({
        sellerId: opts.sellerId,
        badge: quote.skuId as 'verified' | 'fast',
        amountIqd: quote.amountIqd
      });
    }

    const purchase = await (prisma as any).sellerMonetizationPurchase.create({
      data: {
        sellerId: opts.sellerId,
        skuType: quote.skuType,
        skuId: quote.skuId,
        productId: opts.productId || null,
        categoryId: opts.categoryId || null,
        amountIqd: quote.amountIqd,
        durationHours: quote.durationHours,
        paymentMethod: 'WALLET',
        paymentStatus: 'PAID',
        promotionId: promotion?.id || null,
        paymentMeta: {
          paidAt: new Date().toISOString(),
          ...(opts.payload ? { payload: opts.payload } : {}),
          ...(badge ? { badgeEndsAt: badge.endsAt, badgeKey: badge.key } : {})
        }
      }
    });
    return { ok: true, purchase, promotion, badge };
  }

  if (!isOnlineMethod(method)) {
    return {
      ok: false,
      error: `Unsupported payment method: ${method}`,
      status: 400,
      errorKey: 'err_payment_method'
    };
  }

  const storefrontOrgId = await resolveStorefrontOrgId();
  if (!storefrontOrgId) {
    return {
      ok: false,
      error: 'Storefront organization is not configured.',
      status: 503,
      errorKey: 'err_storefront_org'
    };
  }
  const settings = await loadOrgSettingsMap(storefrontOrgId);
  const creds = credentialsFor(method, settings);
  if (!creds) {
    return {
      ok: false,
      error: `${method} is not available.`,
      status: 400,
      errorKey: 'err_payment_unavailable'
    };
  }

  let purchase = await (prisma as any).sellerMonetizationPurchase.create({
    data: {
      sellerId: opts.sellerId,
      skuType: quote.skuType,
      skuId: quote.skuId,
      productId: opts.productId || null,
      categoryId: opts.categoryId || null,
      amountIqd: quote.amountIqd,
      durationHours: quote.durationHours,
      paymentMethod: method,
      paymentStatus: 'PENDING',
      reservedUntil: new Date(Date.now() + 15 * 60 * 1000),
      paymentMeta: opts.payload ? { payload: opts.payload } : undefined
    }
  });

  // SuperQi in-app card: defer provider create until seller submits PAN in the app.
  if (qiInAppCard) {
    const reservedUntil = purchase.reservedUntil;
    purchase = await (prisma as any).sellerMonetizationPurchase.update({
      where: { id: purchase.id },
      data: {
        paymentMeta: {
          ...((purchase.paymentMeta as any) || {}),
          provider: method,
          mode: 'IN_APP_CARD',
          qrCode: null,
          payUrl: null,
          readableCode: null,
          personalAppLink: null,
          validUntil: reservedUntil?.toISOString?.() || reservedUntil || null,
          providerPaymentId: null,
          appChannel: false
        }
      }
    });
    return {
      ok: true,
      purchase,
      payment: {
        provider: method,
        mode: 'IN_APP_CARD',
        paymentId: null,
        qrCode: null,
        payUrl: null,
        readableCode: null,
        personalAppLink: null,
        validUntil: reservedUntil || null,
        appChannel: false
      }
    };
  }

  try {
    const provider = getProvider(method);
    const created = await provider.createPayment({
      orderId: purchase.id,
      amountIqd: quote.amountIqd,
      description: `Lani POS Promote #${purchase.id.slice(0, 8)}`,
      callbackUrl: paymentCallbackUrl(method),
      credentials: creds
    });
    const externalId =
      method === 'FASTPAY' || method === 'ASIAPAY' ? purchase.id : created.externalPaymentId;
    purchase = await (prisma as any).sellerMonetizationPurchase.update({
      where: { id: purchase.id },
      data: {
        externalPaymentId: externalId,
        reservedUntil: created.validUntil ? new Date(created.validUntil) : purchase.reservedUntil,
        paymentMeta: {
          ...((purchase.paymentMeta as any) || {}),
          provider: method,
          qrCode: created.qrCode || null,
          payUrl: created.payUrl || null,
          readableCode: created.readableCode || null,
          personalAppLink: created.personalAppLink || null,
          validUntil: created.validUntil || null,
          providerPaymentId: created.externalPaymentId
        }
      }
    });
  } catch (payErr: any) {
    await (prisma as any).sellerMonetizationPurchase
      .update({
        where: { id: purchase.id },
        data: {
          paymentStatus: 'FAILED',
          paymentMeta: {
            ...((purchase.paymentMeta as any) || {}),
            error: String(payErr?.message || 'Payment initiation failed')
          }
        }
      })
      .catch(() => null);
    return {
      ok: false,
      error: payErr?.message || 'Payment provider failed to start checkout.',
      status: 502,
      purchase
    };
  }

  const meta = (purchase.paymentMeta as any) || {};
  return {
    ok: true,
    purchase,
    payment: {
      provider: purchase.paymentMethod,
      paymentId: purchase.externalPaymentId,
      qrCode: meta.qrCode || null,
      payUrl: meta.payUrl || meta.personalAppLink || null,
      readableCode: meta.readableCode || null,
      personalAppLink: meta.personalAppLink || null,
      validUntil: meta.validUntil || purchase.reservedUntil || null
    }
  };
}

/**
 * Idempotent: only the call that moves a SellerMonetizationPurchase from
 * PENDING to PAID grants the promo or badge. The app poll and the provider
 * webhook can both arrive while the row is still pending. Never trust the
 * client — call only after provider confirmation.
 */
export async function markSellerMonetizationPaid(
  purchaseId: string,
  confirmedAmountIqd?: number
): Promise<
  | { ok: true; already: boolean; promotion?: any; badge?: any }
  | { ok: false; reason: string }
> {
  const purchase = await (prisma as any).sellerMonetizationPurchase.findUnique({
    where: { id: purchaseId }
  });
  if (!purchase) return { ok: false, reason: 'not_found' };
  if (purchase.paymentStatus === 'PAID') return { ok: true, already: true };
  if (purchase.paymentStatus !== 'PENDING') return { ok: false, reason: `status_${purchase.paymentStatus}` };
  if (purchase.skuType !== 'PROMO' && purchase.skuType !== 'BADGE') {
    return { ok: false, reason: 'unknown_sku' };
  }

  if (confirmedAmountIqd != null) {
    const diff = Math.abs(Math.round(Number(confirmedAmountIqd)) - Math.round(Number(purchase.amountIqd)));
    if (diff > 1) return { ok: false, reason: 'amount_mismatch' };
  }

  const meta = (purchase.paymentMeta as any) || {};
  const paidAt = new Date().toISOString();
  const claimed = await (prisma as any).sellerMonetizationPurchase.updateMany({
    where: { id: purchaseId, paymentStatus: 'PENDING' },
    data: {
      paymentStatus: 'PAID',
      paymentMeta: { ...meta, paidAt }
    }
  });
  const statusAfter =
    Number(claimed?.count) === 1
      ? 'PAID'
      : (
          await (prisma as any).sellerMonetizationPurchase.findUnique({
            where: { id: purchaseId },
            select: { paymentStatus: true }
          })
        )?.paymentStatus;

  let granted: { promotion?: any; badge?: any; fulfillSkipped?: string };
  try {
    const result = await grantSellerMonetizationOnce(claimed?.count, statusAfter, async () => {
      if (purchase.skuType === 'PROMO') {
        const { assertCanPurchasePromotion } = await import('./entitlements.js');
        try {
          await assertCanPurchasePromotion({
            sellerId: purchase.sellerId,
            kind: purchase.skuId,
            productId: purchase.productId
          });
        } catch (err: any) {
          // Slot filled while payment was pending — stay paid, do not grant a second promo.
          if (err?.errorKey === 'err_promo_already_active' || err?.errorKey === 'err_promo_slot_full') {
            return { fulfillSkipped: String(err.errorKey) };
          }
          throw err;
        }
        const promotion = await fulfillPromotion({
          sellerId: purchase.sellerId,
          kind: purchase.skuId,
          productId: purchase.productId,
          categoryId: purchase.categoryId,
          payload: meta.payload && typeof meta.payload === 'object' ? meta.payload : null,
          amountIqd: purchase.amountIqd,
          durationHours: purchase.durationHours ?? undefined
        });
        return { promotion };
      }
      const badge = await fulfillBadge({
        sellerId: purchase.sellerId,
        badge: String(purchase.skuId).toLowerCase() === 'fast' ? 'fast' : 'verified',
        amountIqd: purchase.amountIqd
      });
      return { badge };
    });
    if (!result.ok) return { ok: false, reason: result.reason };
    if (result.already) return { ok: true, already: true };
    granted = result.granted;
  } catch (err) {
    if (Number(claimed?.count) === 1) {
      await (prisma as any).sellerMonetizationPurchase.updateMany({
        where: { id: purchaseId, paymentStatus: 'PAID' },
        data: { paymentStatus: 'PENDING' }
      });
    }
    throw err;
  }

  const promotion = granted.promotion;
  const badge = granted.badge;
  await (prisma as any).sellerMonetizationPurchase.update({
    where: { id: purchaseId },
    data: {
      promotionId: promotion?.id || null,
      paymentMeta: {
        ...meta,
        paidAt,
        ...(granted.fulfillSkipped ? { fulfillSkipped: granted.fulfillSkipped } : {}),
        ...(badge ? { badgeEndsAt: badge.endsAt, badgeKey: badge.key } : {})
      }
    }
  });

  try {
    await prisma.platformLedgerEntry.create({
      data: {
        accountType: 'PLATFORM_REVENUE',
        entryType: 'PAYMENT_CAPTURED',
        sellerId: purchase.sellerId,
        paymentMethod: purchase.paymentMethod,
        grossIqd: purchase.amountIqd,
        feeIqd: 0,
        netIqd: purchase.amountIqd,
        idempotencyKey: `seller_monetization:${purchaseId}`,
        meta: {
          kind: purchase.skuType,
          skuId: purchase.skuId,
          sellerMonetizationPurchaseId: purchaseId,
          promotionId: promotion?.id || null,
          ...(granted.fulfillSkipped ? { fulfillSkipped: granted.fulfillSkipped } : {})
        }
      }
    });
  } catch {
    // Unique idempotencyKey collision on retry — already credited.
  }

  return { ok: true, already: false, promotion, badge };
}

export async function markSellerMonetizationFailedOrExpired(
  purchaseId: string,
  next: 'FAILED' | 'EXPIRED' | 'CANCELLED'
): Promise<void> {
  const purchase = await (prisma as any).sellerMonetizationPurchase.findUnique({
    where: { id: purchaseId }
  });
  if (!purchase) return;
  if (purchase.paymentStatus !== 'PENDING') return;
  await (prisma as any).sellerMonetizationPurchase.update({
    where: { id: purchaseId },
    data: { paymentStatus: next }
  });
}

export async function activePromotions(kinds?: string[]) {
  const now = new Date();
  return (prisma as any).listingPromotion.findMany({
    where: {
      isActive: true,
      startsAt: { lte: now },
      endsAt: { gte: now },
      ...(kinds?.length ? { kind: { in: kinds } } : {})
    },
    orderBy: [{ priority: 'desc' }, { createdAt: 'desc' }]
  });
}

export async function sponsoredProductIds(
  kinds: PromoKind[]
): Promise<Map<string, { kind: string; priority: number }>> {
  const rows = await activePromotions(kinds);
  const uuids = [
    ...new Set(
      (rows || [])
        .map((r: any) => String(r.productId || '').trim())
        .filter((id: string): id is string => Boolean(id))
    )
  ] as string[];
  const { publicProductId } = await import('../utils/productVariants.js');
  const products = uuids.length
    ? await (prisma as any).product.findMany({
        where: { id: { in: uuids } },
        include: {
          variants: {
            select: { sku: true, createdAt: true },
            orderBy: { createdAt: 'asc' },
            take: 8
          }
        }
      })
    : [];
  const uuidToPublic = new Map<string, string>();
  for (const p of products as any[]) {
    const pub = String(publicProductId(p) || p.id || '').trim();
    if (pub) uuidToPublic.set(String(p.id), pub);
  }

  const map = new Map<string, { kind: string; priority: number }>();
  const put = (key: string, kind: string, priority: number) => {
    if (!key) return;
    const prev = map.get(key);
    if (!prev || priority > prev.priority) {
      map.set(key, { kind, priority });
    }
  };
  for (const r of rows || []) {
    const uuid = String(r.productId || '').trim();
    if (!uuid) continue;
    const kind = String(r.kind);
    const priority = Number(r.priority) || 0;
    // Clients / public catalog use LC SKU as `id`; promos store UUID.
    put(uuid, kind, priority);
    put(uuidToPublic.get(uuid) || '', kind, priority);
  }
  return map;
}

/** Product IDs in the Market Plus early-deals window (first 24h of an active DEALS_SLOT). */
export async function earlyDealProductIds(windowMs = 24 * 3600_000): Promise<Set<string>> {
  const rows = await activePromotions(['DEALS_SLOT']);
  const cutoff = Date.now() - windowMs;
  const uuids = [
    ...new Set(
      (rows || [])
        .filter((r: any) => new Date(r.startsAt).getTime() >= cutoff)
        .map((r: any) => String(r.productId || '').trim())
        .filter((id: string): id is string => Boolean(id))
    )
  ] as string[];
  if (!uuids.length) return new Set<string>();
  const { publicProductId } = await import('../utils/productVariants.js');
  const products = await (prisma as any).product.findMany({
    where: { id: { in: uuids } },
    include: {
      variants: {
        select: { sku: true, createdAt: true },
        orderBy: { createdAt: 'asc' },
        take: 8
      }
    }
  });
  const ids = new Set<string>();
  for (const uuid of uuids) ids.add(uuid);
  for (const p of products as any[]) {
    ids.add(String(p.id));
    const pub = String(publicProductId(p) || '').trim();
    if (pub) ids.add(pub);
  }
  return ids;
}

export async function buyerMembershipTier(
  buyerId: string | null | undefined
): Promise<PaidMembershipPlan | null> {
  if (!buyerId) return null;
  const now = new Date();
  const row = await (prisma as any).buyerMembership.findFirst({
    where: {
      buyerId,
      plan: { in: paidMembershipPlans() },
      isActive: true,
      endsAt: { gte: now },
    },
    orderBy: { endsAt: 'desc' },
  });
  if (!row) return null;
  return storedMembershipPlan(String(row.plan || '')) ?? 'PLUS';
}

export async function activeBuyerPlus(buyerId: string | null | undefined): Promise<boolean> {
  return (await buyerMembershipTier(buyerId)) != null;
}

/** Resolve a plan by id from the current catalog, falling back to the first plan. */
export async function resolveMarketPlusPlan(planId?: string | null): Promise<MarketPlusPlan> {
  const catalog = await getMonetizationCatalog();
  const plans = catalog.marketPlus.plans;
  const found = planId ? plans.find((p) => p.id === planId) : null;
  return found || plans[0];
}

export async function activateMarketPlus(opts: {
  buyerId: string;
  amountIqd?: number;
  days?: number;
  plan?: PaidMembershipPlan;
}): Promise<any> {
  const catalog = await getMonetizationCatalog();
  const days = Math.max(1, opts.days ?? catalog.marketPlus.days ?? 30);
  const amountIqd = opts.amountIqd ?? catalog.marketPlus.priceIqd;
  const now = new Date();

  const incoming: PaidMembershipPlan =
    opts.plan === 'PRO' ? 'PRO' : opts.plan === 'SHOP' ? 'SHOP' : 'PLUS';
  const existing = await (prisma as any).buyerMembership.findFirst({
    where: {
      buyerId: opts.buyerId,
      plan: { in: paidMembershipPlans() },
      isActive: true,
      endsAt: { gte: now },
    },
    orderBy: { endsAt: 'desc' }
  });

  // Renew: extend from current endsAt (no stacking of separate active rows).
  if (existing) {
    const existingEnd = new Date(existing.endsAt).getTime();
    const base = existingEnd > now.getTime() ? existingEnd : now.getTime();
    return (prisma as any).buyerMembership.update({
      where: { id: existing.id },
      data: {
        endsAt: new Date(base + days * 86400_000),
        plan: higherMembershipPlan(String(existing.plan || ''), incoming),
        amountIqd: Number(existing.amountIqd || 0) + amountIqd,
        isActive: true
      }
    });
  }

  const startsAt = now;
  const endsAt = new Date(startsAt.getTime() + days * 86400_000);
  await (prisma as any).buyerMembership.updateMany({
    where: { buyerId: opts.buyerId, isActive: true },
    data: { isActive: false }
  });
  return (prisma as any).buyerMembership.create({
    data: {
      id: randomUUID(),
      buyerId: opts.buyerId,
      plan: incoming,
      startsAt,
      endsAt,
      amountIqd,
      isActive: true
    }
  });
}

/**
 * Apply a provider-confirmed membership payment once.
 * PENDING is the normal path. CANCELLED / FAILED / EXPIRED still apply when
 * the buyer paid a session that checkout replaced or the hold closed.
 * Only the call that claims the row activates the plan.
 * Never trust the client — call only after provider/webhook confirmation.
 */
export async function markMembershipPaid(
  purchaseId: string,
  confirmedAmountIqd?: number
): Promise<{ ok: true; already: boolean; membership?: any } | { ok: false; reason: string }> {
  const purchase = await (prisma as any).membershipPurchase.findUnique({ where: { id: purchaseId } });
  if (!purchase) return { ok: false, reason: 'not_found' };
  if (purchase.paymentStatus === 'PAID') return { ok: true, already: true };
  if (!membershipPaymentCanCapture(purchase.paymentStatus)) {
    return { ok: false, reason: `status_${purchase.paymentStatus}` };
  }

  if (confirmedAmountIqd != null) {
    const diff = Math.abs(Math.round(Number(confirmedAmountIqd)) - Math.round(Number(purchase.amountIqd)));
    if (diff > 1) return { ok: false, reason: 'amount_mismatch' };
  }

  const meta = (purchase.paymentMeta as any) || {};
  const claimed = await (prisma as any).membershipPurchase.updateMany({
    where: {
      id: purchaseId,
      paymentStatus: { in: ['PENDING', 'FAILED', 'EXPIRED', 'CANCELLED'] }
    },
    data: {
      paymentStatus: 'PAID',
      paymentMeta: {
        ...meta,
        paidAt: new Date().toISOString()
      }
    }
  });
  const statusAfter =
    Number(claimed?.count) === 1
      ? 'PAID'
      : (
          await (prisma as any).membershipPurchase.findUnique({
            where: { id: purchaseId },
            select: { paymentStatus: true }
          })
        )?.paymentStatus;
  const claim = resolveMembershipClaim(claimed?.count, statusAfter);
  if (!claim.ok) return { ok: false, reason: claim.reason };
  if (claim.already) return { ok: true, already: true };

  let membership: { id: string };
  try {
    membership = await activateMarketPlus({
      buyerId: purchase.buyerId,
      amountIqd: purchase.amountIqd,
      days: purchase.planDays,
      plan: membershipTierForPlanId(String(purchase.planId || '')),
    });
  } catch (err) {
    await (prisma as any).membershipPurchase.updateMany({
      where: { id: purchaseId, paymentStatus: 'PAID' },
      data: { paymentStatus: 'PENDING' }
    });
    throw err;
  }

  await (prisma as any).membershipPurchase.update({
    where: { id: purchaseId },
    data: { membershipId: membership.id }
  });

  try {
    await prisma.platformLedgerEntry.create({
      data: {
        accountType: 'PLATFORM_REVENUE',
        entryType: 'PAYMENT_CAPTURED',
        sellerId: null,
        paymentMethod: purchase.paymentMethod,
        grossIqd: purchase.amountIqd,
        feeIqd: 0,
        netIqd: purchase.amountIqd,
        idempotencyKey: `membership:${purchaseId}`,
        meta: { kind: 'MARKET_PLUS', membershipPurchaseId: purchaseId, planId: purchase.planId }
      }
    });
  } catch {
    // Unique idempotencyKey collision on retry — already credited.
  }

  return { ok: true, already: false, membership };
}

export async function markMembershipFailedOrExpired(
  purchaseId: string,
  next: 'FAILED' | 'EXPIRED' | 'CANCELLED'
): Promise<void> {
  const purchase = await (prisma as any).membershipPurchase.findUnique({ where: { id: purchaseId } });
  if (!purchase) return;
  if (purchase.paymentStatus !== 'PENDING') return;
  await (prisma as any).membershipPurchase.update({
    where: { id: purchaseId },
    data: { paymentStatus: next }
  });
}

export async function resolveShippingFee(opts: {
  sellerId: string;
  governorate: string;
  cartTotalIqd: number;
  buyerId?: string | null;
}): Promise<{
  feeIqd: number;
  freeShippingApplied: boolean;
  freeShippingThresholdIqd: number;
  plusWaived: boolean;
  etaHoursMin: number;
  etaHoursMax: number;
  codAllowed: boolean;
}> {
  const threshold = await getPlatformSettingNumber('platform:freeShippingThresholdIqd', 150000);
  const { hasBuyerMarketPlus } = await import('./entitlements.js');
  const plus = await hasBuyerMarketPlus(opts.buyerId);
  const zone = await (prisma as any).shippingZone.findFirst({
    where: {
      sellerId: opts.sellerId,
      governorate: { equals: opts.governorate, mode: 'insensitive' }
    }
  });
  const baseFee = zone ? Number(zone.feeIqd) : 5000;
  const thresholdFree = opts.cartTotalIqd >= threshold;
  const free = plus || thresholdFree;
  return {
    feeIqd: free ? 0 : baseFee,
    freeShippingApplied: free,
    freeShippingThresholdIqd: threshold,
    plusWaived: plus,
    etaHoursMin: zone?.etaHoursMin ?? 24,
    etaHoursMax: zone?.etaHoursMax ?? 72,
    codAllowed: zone?.codAllowed !== false
  };
}
