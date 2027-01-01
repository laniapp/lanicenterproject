import { Request, Response, NextFunction } from 'express';
import bcrypt from 'bcryptjs';
import crypto from 'crypto';
import jwt from 'jsonwebtoken';
import { prisma } from '../db.js';
import { deletionPendingPayload } from './storefrontTokens.js';
import { ENV } from '../config/env.js';
import {
  BUYER_ACCESS_TTL,
  BUYER_ACCESS_TTL_SEC,
  BUYER_REFRESH_DAYS
} from '../config/sessionTtl.js';
import { PLAY_APPS } from '../config/playTesting.js';
import { readPublishedAppVersion, readPublishedBuyerDesktopVersion, maxAppVersion, compareAppVersions, downloadPublicOrigin } from '../utils/publishedAppVersion.js';
import { resolveSellerLogoUrl } from '../utils/storeLogo.js';
import { AuthenticatedRequest } from '../middleware/security.js';
import { buildPriceTiers, resolveUnitPriceForQty, pickVariantForQty, resolveProductUnitPriceForQty, resolveVariantUnitPriceForQty, variantDisplayLabel, normalizeMoqPriceTiers, pricedVariantContext, primaryUnitPrice } from '../utils/pricing.js';
import {
  aggregateFromVariants,
  mapVariantPublic,
  publicVariantsForStorefront,
  publicProductId,
  findProductByPublicRef,
  resolveVariantId,
  canonicalizeProductSku,
  productTracksInventory,
  productIsInStock
} from '../utils/productVariants.js';
import { requestLocale, type AppLocale } from '../utils/requestLocale.js';
import { sellerPublicNames } from '../utils/sellerPublicName.js';
import {
  credentialsFor,
  getProvider,
  isOnlineMethod,
  requiresSingleSellerCheckout,
  listPublicPaymentMethods,
  loadOrgSettingsMap as loadWalletSettingsMap,
  markOrderPaid,
  normalizePaymentMethod,
  paymentCallbackUrl,
  resolvePaymentAppChannel,
  resolveQiInAppCard,
  reserveStock,
  releaseStock,
  applyOrderStockClose,
  reserveLinesFromPaymentMeta,
  toIntegerIqd
} from '../services/payments/index.js';
import { stockLinesFromMeta, codStockHeld } from '../services/payments/stockMeta.js';
import { providerDemoEnabled } from '../services/payments/demoMode.js';
import { appendTimeline, seedTimeline, publicTracking } from '../services/orderTracking.js';
import { quoteCoupon, incrementCouponUse, releaseCouponUse } from '../services/couponService.js';
import { runWalletCharge } from '../services/walletCouponCheckout.js';
import { claimBuyerCart, restoreBuyerCart } from '../services/checkoutCart.js';
import type { ClaimedCartItem } from '../services/checkoutCartLogic.js';
import { verifyGoogleIdToken } from '../services/googleIdToken.js';
import { decideGoogleEmailLink } from '../services/googleEmailLink.js';
import { PaymentWebhookController } from './paymentWebhookController.js';
import { signMediaAbsoluteUrl, signMediaPath } from '../utils/signedMedia.js';
import { persistUploadedImage, unlinkPublicUpload } from '../utils/imageStore.js';
import { cachedDiversifiedIds, diversifyPublicProducts, diversifyRoundRobinIds } from '../utils/catalogDiversity.js';
import { parseDataLane, productLaneAnd, requestDataLane, sellerLaneWhere } from '../services/dataLane.js';
import {
  createOtpCode,
  sendOtpViaOtpiq,
  storePhoneOtp,
  consumePhoneOtpCode,
  normalizeIraqPhone,
  debugCodeField
} from '../services/otpService.js';
import {
  startPhoneVerification,
} from '../services/phoneVerifyOrchestrator.js';
import { unpackSummaryLocales } from '../services/productI18n.js';
import { parseOptionalCoords, coordsPayload } from '../utils/geoCoords.js';
import { clientIp, isDirectLoopback } from '../utils/ipLookup.js';
import { resolveStorefrontOrgId } from '../services/storefrontOrg.js';
import { buyerAccessTokenStampOk, passwordSessionStamp } from '../middleware/sessionCookies.js';

/** Built-in category display names so UI stays monolingual per app language. */
const CATEGORY_I18N: Record<string, { en: string; ckb: string; ar: string }> = {
  furniture: { en: 'Furniture', ckb: 'کەلوپەلی ماڵ', ar: 'أثاث' },
  lighting: { en: 'Lighting', ckb: 'ڕووناکی', ar: 'إضاءة' },
  bedroom: { en: 'Bedroom', ckb: 'ژووری خەوتن', ar: 'غرفة نوم' },
  storage: { en: 'Storage', ckb: 'کۆگا', ar: 'تخزين' },
  decor: { en: 'Decor', ckb: 'ڕازاندنەوە', ar: 'ديكور' },
  office: { en: 'Office', ckb: 'ئۆفیس', ar: 'مكتب' },
  general: { en: 'General', ckb: 'گشتی', ar: 'عام' }
};

const JWT_SECRET = () => ENV.JWT_SECRET;

/** Uploads are served by the API host, not the marketing APP_URL. */
const mediaOrigin = () =>
  String(ENV.API_PUBLIC_URL || ENV.APP_URL || 'https://api.lanicenter.com').replace(/\/$/, '');

type StorefrontRequest = AuthenticatedRequest & {
  buyer?: { id: string; email?: string | null; phone?: string | null; name: string };
};

const iraqPhoneNormalize = (raw: string): string | null => {
  const digits = String(raw || '').replace(/\D/g, '');
  if (!digits) return null;
  if (digits.startsWith('964') && digits.length >= 12) return digits;
  if (digits.startsWith('07') && digits.length === 11) return `964${digits.slice(1)}`;
  if (digits.startsWith('7') && digits.length === 10) return `964${digits}`;
  return digits.length >= 10 ? digits : null;
};

const PRODUCT_VARIANTS_INCLUDE = {
  variants: { orderBy: { createdAt: 'asc' as const } },
  attributeValues: { include: { attribute: true } }
};

function mapPublicAttributeValues(rows: any[] | undefined) {
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({
    attributeId: r.attributeId,
    attributeName: r.attribute?.attributeName || null,
    attributeType: r.attribute?.attributeType || null,
    value: r.value
  }));
}

/** Parse `attrs=id:value,id2:value2` or repeated `attrId=value` style pairs. */
function parseAttrFacetQuery(query: Record<string, unknown>): Array<{ attributeId: string; value: unknown }> {
  const out: Array<{ attributeId: string; value: unknown }> = [];
  const raw = String(query.attrs || '').trim();
  if (raw) {
    for (const part of raw.split(',')) {
      const idx = part.indexOf(':');
      if (idx <= 0) continue;
      const attributeId = part.slice(0, idx).trim();
      const value = part.slice(idx + 1).trim();
      if (attributeId && value !== '') out.push({ attributeId, value });
    }
  }
  // Also support attrs[attributeId]=value query bags if express parsed them as object
  const bag = query.attr;
  if (bag && typeof bag === 'object' && !Array.isArray(bag)) {
    for (const [k, v] of Object.entries(bag as Record<string, unknown>)) {
      const attributeId = String(k || '').trim();
      if (!attributeId) continue;
      out.push({ attributeId, value: v });
    }
  }
  return out;
}

async function categoryIdsInSubtree(categoryId: string): Promise<string[]> {
  const { platformCategoryWhere } = await import('../services/categoryTaxonomy.js');
  const cat = await (prisma as any).category.findFirst({
    where: { id: categoryId, ...platformCategoryWhere },
    select: { id: true }
  });
  if (!cat) return [];
  const rows = await (prisma as any).categoryClosure.findMany({
    where: { ancestorId: categoryId },
    select: { descendantId: true }
  });
  const ids = rows.map((r: any) => r.descendantId as string);
  return ids.length ? ids : [categoryId];
}

function localizedCategoryLabel(raw: unknown, lang: AppLocale): string {
  const name = String(raw || '').trim() || 'General';
  const i18n = CATEGORY_I18N[name.toLowerCase()];
  if (!i18n) return name;
  return i18n[lang] || i18n.en;
}

function categoryPublicFields(raw: unknown) {
  const name = String(raw || '').trim() || 'General';
  const i18n = CATEGORY_I18N[name.toLowerCase()];
  if (!i18n) {
    return { name, nameEn: name, nameCkb: name, nameAr: name };
  }
  return { name: i18n.ckb, nameEn: i18n.en, nameCkb: i18n.ckb, nameAr: i18n.ar };
}

const toPublicProduct = (p: any, origin: string, qtyHint?: number, lang: AppLocale = 'ckb') => {
  const allVariants = Array.isArray(p.variants) ? p.variants : [];
  const variants = publicVariantsForStorefront(allVariants);
  const agg = aggregateFromVariants(allVariants, p);
  const moqTiers = normalizeMoqPriceTiers(p.priceTiers);
  const wholesaleMoq = Math.max(1, Number(p.wholesaleMoq) || 1);
  const dividerMoq = Math.max(1, Number(p.dividerMoq) || 1);
  const listPriceNum = Number(p.listPrice ?? 0);
  const salePriceNum = p.salePrice != null ? Number(p.salePrice) : NaN;

  const collected: string[] = [];
  const pushRaw = (v: unknown) => {
    const s = String(v || '').trim();
    if (!s || collected.includes(s) || collected.length >= 5) return;
    collected.push(s);
  };
  if (Array.isArray(p.images)) {
    for (const item of p.images) pushRaw(item);
  }
  pushRaw(p.image);
  for (const v of allVariants) pushRaw(v?.imageUrl);
  const galleryUrls = collected.slice(0, 5).map((u) => {
    if (/^https?:\/\//i.test(u) && !u.includes('/uploads/')) return u.split('?')[0];
    return signMediaAbsoluteUrl(u, origin);
  });
  const imageUrl = galleryUrls[0] || null;

  const brandRaw = String(p.brand || '').trim();
  const brandBroken =
    !brandRaw ||
    (/brand/i.test(brandRaw) && /[⟦⟧\[\]??]/.test(brandRaw)) ||
    brandRaw.toLowerCase() === 'null' ||
    brandRaw.toLowerCase() === 'undefined';
  const brand = brandBroken ? (ENV.OTP_BRAND_NAME || 'Lani') : brandRaw;

  const qty = Number.isFinite(Number(qtyHint)) && Number(qtyHint) > 0 ? Number(qtyHint) : 1;
  const productCtx = { ...p, variants, priceTiers: moqTiers.length ? moqTiers : p.priceTiers };
  const pick = pickVariantForQty(productCtx, qty);
  const tierSource = pick
    ? pricedVariantContext(productCtx, pick)
    : productCtx;
  const priceTiers = buildPriceTiers(tierSource);
  const resolved = resolveUnitPriceForQty(tierSource, qty);
  let retail = primaryUnitPrice(tierSource) || Number(agg.retailPrice ?? 0);
  if (Number.isFinite(salePriceNum) && salePriceNum > 0) retail = salePriceNum;
  const wholesale = Number(agg.wholesalePrice ?? 0);
  const divider = Number(agg.dividerPrice ?? 0);
  const summaries = unpackSummaryLocales(p.summary);
  const stockTotal = Math.max(0, Number(agg.stock || 0));
  const compareAt = listPriceNum > retail && retail > 0 ? listPriceNum : null;
  const discountPct =
    compareAt && retail > 0 ? Math.max(0, Math.round(((compareAt - retail) / compareAt) * 100)) : 0;
  // Public product id is always the immutable LC SKU (never the internal UUID).
  const lcId = publicProductId(p) || String(agg.sku || p.id);

  return {
    id: lcId,
    sellerId: p.sellerId || null,
    sku: lcId,
    nameEn: p.nameEn,
    nameCkb: p.nameCkb,
    nameAr: p.nameAr,
    name: p.nameCkb || p.nameEn,
    category: localizedCategoryLabel(p.category, lang),
    categoryId: p.categoryId || null,
    brand,
    colors: p.colors,
    colorOptions: (() => {
      const rows = Array.isArray(p.colorOptions) ? p.colorOptions : [];
      return rows.map((row: any) => {
        if (!row || typeof row !== 'object') return row;
        const img = String(row.imageUrl || '').trim();
        if (!img) return row;
        if (/^https?:\/\//i.test(img) && !img.includes('/uploads/')) return row;
        return { ...row, imageUrl: signMediaAbsoluteUrl(img, origin) };
      });
    })(),
    size: p.size,
    attributeOptions: p.attributeOptions || null,
    attributes: mapPublicAttributeValues(p.attributeValues),
    // Never expose packed JSON to clients — only plain locale strings.
    summary: summaries.ckb || summaries.en || summaries.ar || null,
    summaryEn: summaries.en || null,
    summaryCkb: summaries.ckb || null,
    summaryAr: summaries.ar || null,
    material: p.productType || null,
    model: p.productModel || null,
    price: retail,
    retailPrice: retail,
    compareAtPrice: compareAt,
    discountPercent: discountPct > 0 ? discountPct : 0,
    condition: p.condition || 'NEW',
    listPrice: compareAt,
    salePrice: Number.isFinite(salePriceNum) ? salePriceNum : null,
    laniChoice: !!p.laniChoice,
    fastShipHours: p.fastShipHours ?? null,
    sampleAvailable: !!p.sampleAvailable,
    soldCount: Number(p.soldCount || 0),
    reorderRate: p.reorderRate ?? null,
    inTheBox: p.inTheBox || null,
    warrantyText: p.warrantyText || null,
    keyAttributes: p.keyAttributes || null,
    customization: p.customization || null,
    dealEndsAt: p.dealEndsAt || null,
    wholesalePrice: wholesale > 0 ? wholesale : null,
    wholesaleMoq,
    dividerPrice: divider > 0 ? divider : null,
    dividerMoq,
    priceTiers,
    resolvedPrice: resolved,
    unitPrice: resolved.unitPrice,
    tier: resolved.tier,
    priceUnit: 'IQD',
    paymentMethods: ['COD'],
    isAvailable: p.isAvailable !== false,
    trackInventory: productTracksInventory(p),
    inStock: productIsInStock(p, stockTotal),
    stockTotal: productTracksInventory(p) ? stockTotal : null,
    image: imageUrl,
    images: galleryUrls,
    videoUrl: p.videoUrl ? signMediaAbsoluteUrl(String(p.videoUrl), origin) : null,
    variants: variants.map((v: any) => mapVariantPublic(v, lcId)),
    variantId: pick
      ? canonicalizeProductSku(pick.sku) || String(pick.sku || '').trim() || pick.id
      : null,
    fulfillmentMode: p.fulfillmentMode || 'STOCK',
    sourceStore: p.sourceStore || null
  };
};

const loadOrgSettingsMap = async (sellerId: string) => {
  const prefix = `seller:${sellerId}:`;
  const [globalRows, orgRows] = await Promise.all([
    prisma.setting.findMany({
      where: { key: { in: ['companyName', 'sysFavicon', 'storeBranches', 'sysLang'] } }
    }),
    prisma.setting.findMany({
      where: { key: { startsWith: prefix } }
    })
  ]);
  const map = new Map<string, string>();
  for (const row of globalRows) map.set(row.key, row.value);
  for (const row of orgRows) {
    map.set(row.key.slice(prefix.length), row.value);
  }
  return map;
};

const issueBuyerTokens = async (buyer: {
  id: string;
  email?: string | null;
  phone?: string | null;
  name: string;
  dataLane?: string | null;
  avatarUrl?: string | null;
  phoneVerified?: boolean | null;
  mfaEnabled?: boolean | null;
  passwordHash?: string | null;
  deletionRequestedAt?: Date | string | null;
  deletionEffectiveAt?: Date | string | null;
}) => {
  const pending = deletionPendingPayload(buyer);
  if (pending) return pending;
  // Access token: minimal claims only (no email/phone/name PII in JWT).
  const accessToken = jwt.sign(
    {
      typ: 'buyer',
      buyerId: buyer.id,
      role: 'BUYER',
      dataLane: String(buyer.dataLane || 'PUBLIC').toUpperCase() === 'TEST' ? 'TEST' : 'PUBLIC',
      pwd: passwordSessionStamp(String(buyer.passwordHash || ''))
    },
    JWT_SECRET(),
    { expiresIn: BUYER_ACCESS_TTL }
  );

  const refreshRaw = crypto.randomBytes(48).toString('hex');
  const tokenHash = crypto.createHash('sha256').update(refreshRaw).digest('hex');
  const expiresAt = new Date(Date.now() + BUYER_REFRESH_DAYS * 24 * 60 * 60 * 1000);

  await (prisma as any).buyerRefreshToken.create({
    data: { buyerId: buyer.id, tokenHash, expiresAt }
  });

  return {
    accessToken,
    refreshToken: refreshRaw,
    expiresIn: BUYER_ACCESS_TTL_SEC,
    buyer: {
      id: buyer.id,
      name: buyer.name,
      email: buyer.email,
      phone: buyer.phone,
      phoneVerified: !!(buyer as any).phoneVerified,
      avatarUrl: buyer.avatarUrl ? signMediaPath(String(buyer.avatarUrl)) : '',
      mfaEnabled: !!(buyer as any).mfaEnabled,
      dataLane: parseDataLane(buyer.dataLane)
    }
  };
};

const publicBuyer = (b: any) => ({
  id: b.id,
  name: b.name,
  email: b.email,
  phone: b.phone,
  phoneVerified: !!b.phoneVerified,
  phoneVerifiedAt: b.phoneVerifiedAt || null,
  avatarUrl: b.avatarUrl ? signMediaPath(String(b.avatarUrl)) : '',
  mfaEnabled: !!b.mfaEnabled,
  createdAt: b.createdAt,
  dataLane: parseDataLane(b?.dataLane)
});

/** Download Google profile photo once and store under /uploads (local paths only). */
async function persistGoogleAvatarIfNeeded(
  buyer: any,
  pictureUrl?: string | null
): Promise<any> {
  if (!pictureUrl || String(buyer?.avatarUrl || '').trim()) return buyer;
  try {
    const res = await fetch(String(pictureUrl), {
      signal: AbortSignal.timeout(8000),
    } as any);
    if (!res.ok) return buyer;
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 64 || buf.length > 2_500_000) return buyer;
    const ctype = (res.headers.get('content-type') || 'image/jpeg')
      .split(';')[0]
      .trim();
    if (!ctype.startsWith('image/')) return buyer;
    const dataUrl = `data:${ctype};base64,${buf.toString('base64')}`;
    const saved = await persistUploadedImage(
      dataUrl,
      'avatars',
      `buyer-${buyer.id}-g${Date.now().toString(36)}`,
      'buyers'
    );
    if (!saved) return buyer;
    return await (prisma as any).buyer.update({
      where: { id: buyer.id },
      data: { avatarUrl: saved },
    });
  } catch {
    return buyer;
  }
}

const BUYER_MFA_TYP = 'buyer_mfa';

const issueBuyerMfaToken = (buyerId: string) =>
  jwt.sign({ typ: BUYER_MFA_TYP, buyerId }, JWT_SECRET(), { expiresIn: '10m' });

const readBuyerMfaToken = (raw: string): string | null => {
  try {
    const decoded: any = jwt.verify(String(raw || ''), JWT_SECRET(), { algorithms: ['HS256'] });
    if (decoded?.typ !== BUYER_MFA_TYP || !decoded?.buyerId) return null;
    return String(decoded.buyerId);
  } catch {
    return null;
  }
};

/** When authenticator is enabled, return MFA challenge instead of session tokens. */
const maybeBuyerMfaChallenge = async (buyer: any, res: Response) => {
  if (!(buyer?.mfaEnabled && buyer?.mfaSecret)) return false;
  res.json({
    status: 'ok',
    requires2FA: true,
    mfaToken: issueBuyerMfaToken(buyer.id),
    methods: { totp: true },
    message: 'Enter your authenticator code'
  });
  return true;
};

async function attachBuyerFromAuthHeader(req: StorefrontRequest): Promise<boolean> {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) return false;
  const token = authHeader.slice(7).trim();
  try {
    const decoded: any = jwt.verify(token, JWT_SECRET(), { algorithms: ['HS256'] });
    if (decoded?.typ !== 'buyer' || !decoded?.buyerId) return false;
    const buyerId = String(decoded.buyerId);
    // Prefer DB profile (JWT no longer carries PII).
    const row = await (prisma as any).buyer.findUnique({
      where: { id: buyerId },
      select: {
        id: true,
        email: true,
        phone: true,
        name: true,
        isActive: true,
        dataLane: true,
        phoneVerified: true,
        passwordHash: true,
      }
    });
    if (!row || row.isActive === false) return false;
    if (!buyerAccessTokenStampOk(decoded.pwd, row.passwordHash)) return false;
    const dataLane =
      String(row.dataLane || decoded.dataLane || 'PUBLIC').toUpperCase() === 'TEST'
        ? 'TEST'
        : 'PUBLIC';
    req.buyer = {
      id: row.id,
      email: row.email || null,
      phone: row.phone || null,
      name: String(row.name || 'Customer'),
      phoneVerified: !!row.phoneVerified,
      dataLane
    } as any;
    (req as any).dataLane = dataLane;
    return true;
  } catch {
    return false;
  }
}

/** Middleware: require valid buyer JWT (never staff / API key). */
export const authorizeBuyer = async (req: StorefrontRequest, res: Response, next: NextFunction) => {
  if (!(await attachBuyerFromAuthHeader(req))) {
    return res.status(401).json({ error: 'Buyer authentication required.', errorKey: 'err_buyer_auth_required' });
  }
  return next();
};

/** Lock checkout / money actions until phone OTP is proven. */
export const requireBuyerPhoneVerified = (
  req: StorefrontRequest,
  res: Response,
  next: NextFunction
) => {
  const b = req.buyer as any;
  if (!b?.phoneVerified || !String(b.phone || '').trim()) {
    return res.status(403).json({
      error: 'Verify your phone number before continuing.',
      errorKey: 'err_phone_verify_required',
    });
  }
  return next();
};

/** Middleware: attach buyer when Authorization is present; otherwise continue. */
export const optionalBuyer = async (req: StorefrontRequest, _res: Response, next: NextFunction) => {
  await attachBuyerFromAuthHeader(req);
  return next();
};

export class StorefrontController {
  static async health(_req: Request, res: Response) {
    const orgId = await resolveStorefrontOrgId();
    const dlHost = downloadPublicOrigin();
    const published = readPublishedAppVersion();
    // Publishing a new APK writes app-version.json.
    // forceUpdate:true → blocking floor; otherwise published version is a soft (optional) nudge.
    // ENV.MIN_APP_VERSION / SOFT_MIN_APP_VERSION still apply; soft uses the newer of ENV vs published.
    const minAppVersion =
      (ENV.MIN_APP_VERSION || '').trim() ||
      (published?.forceUpdate ? published.version : '') ||
      null;
    // Soft nudge = newer of ENV vs published, never above hosted APK (avoids update loops).
    const publishedSoft = !published?.forceUpdate ? published?.version || null : null;
    const softRaw =
      maxAppVersion(ENV.SOFT_MIN_APP_VERSION, publishedSoft) || null;
    const softMinAppVersion =
      publishedSoft && softRaw && compareAppVersions(softRaw, publishedSoft) > 0
        ? publishedSoft
        : softRaw;
    const buyerDesktop = readPublishedBuyerDesktopVersion();
    const playStoreUrl =
      ENV.PLAY_STORE_URL || PLAY_APPS.buyer.storeUrl;
    const apkDownloadUrl = playStoreUrl;
    const windowsDownloadUrl = dlHost
      ? `${dlHost}/download/windows?app=buyer`
      : null;
    const linuxDownloadUrl = dlHost
      ? `${dlHost}/download/linux?app=buyer`
      : null;
    res.json({
      status: 'ok',
      brand: ENV.OTP_BRAND_NAME || 'Lani',
      storefrontReady: Boolean(orgId),
      timestamp: new Date().toISOString(),
      minAppVersion,
      softMinAppVersion,
      publishedAppVersion: published?.version || buyerDesktop?.version || null,
      playStoreUrl,
      appStoreUrl: ENV.APP_STORE_URL || null,
      apkDownloadUrl,
      joinTestersUrl: 'https://download.lanicenter.com/join',
      windowsDownloadUrl,
      linuxDownloadUrl,
      downloads: {
        buyer: {
          android: playStoreUrl,
          windows: windowsDownloadUrl,
          linux: linuxDownloadUrl
        }
      },
      searchIndexCount: orgId
        ? await (prisma as any).product
            .count({ where: { sellerId: orgId, isAvailable: true } })
            .catch(() => null)
        : null
    });
  }

  /** Anonymous crash / analytics from the app (rate-limited). No PII expected. */
  static async telemetry(req: Request, res: Response) {
    try {
      const body = req.body && typeof req.body === 'object' ? req.body : {};
      const kind = String(body.kind || 'event').slice(0, 32);
      const name = String(body.name || body.message || 'unknown').slice(0, 200);
      const platform = String(body.platform || '').slice(0, 32);
      const appVersion = String(body.appVersion || '').slice(0, 32);
      const stack = String(body.stack || '').slice(0, 4000);
      let meta: Record<string, unknown> | undefined;
      if (body.meta && typeof body.meta === 'object' && !Array.isArray(body.meta)) {
        meta = {};
        for (const [k, v] of Object.entries(body.meta as Record<string, unknown>).slice(0, 20)) {
          const key = String(k).slice(0, 40);
          // Never accept raw search strings / long free text in telemetry.
          if (/^(q|query|search|rewrittenQuery|phone|email|token)$/i.test(key)) continue;
          if (typeof v === 'string') meta[key] = v.slice(0, 120);
          else if (typeof v === 'number' || typeof v === 'boolean') meta[key] = v;
          else if (v == null) meta[key] = null;
        }
      }
      // eslint-disable-next-line no-console
      console.warn('[telemetry]', {
        kind,
        name,
        platform,
        appVersion,
        stack: stack || undefined,
        meta,
        ip: req.ip,
        at: new Date().toISOString()
      });
      res.status(204).end();
    } catch {
      res.status(204).end();
    }
  }

  static async listProducts(req: Request, res: Response) {
    try {
      const sellerId = await resolveStorefrontOrgId();
      if (!sellerId) {
        return res.status(503).json({ error: 'Storefront organization is not configured.', errorKey: 'err_storefront_org' });
      }

      // Marketplace-wide catalog; optional sellerId filter. Platform org pause only blocks when browsing that org alone.
      const filterSellerRaw = String(req.query.sellerId || '').trim();
      const filterSellerIds = filterSellerRaw
        .split(/[,|]/)
        .map((s) => s.trim())
        .filter(Boolean);
      const filterSellerId = filterSellerIds.length === 1 ? filterSellerIds[0] : '';
      const orgId = sellerId;
      if (filterSellerId && filterSellerId === orgId) {
        const settings = await loadOrgSettingsMap(orgId);
        if (String(settings.get('sysStorePaused') || '').toLowerCase() === 'true') {
          return res.json({
            items: [],
            total: 0,
            page: 1,
            pageSize: 24,
            totalPages: 1,
            storePaused: true
          });
        }
      }

      const q = String(req.query.q || req.query.search || '').trim();
      const category = String(req.query.category || '').trim();
      const categoryId = String(req.query.categoryId || req.query.category_id || '').trim();
      const brand = String(req.query.brand || '').trim();
      const material = String(req.query.material || '').trim();
      const color = String(req.query.color || '').trim();
      const colors = color
        .split(/[,|]/)
        .map((s) => s.trim())
        .filter(Boolean);
      const sizeRaw = String(req.query.size || '').trim();
      const sizes = sizeRaw
        .split(/[,|]/)
        .map((s) => s.trim())
        .filter(Boolean);
      const attrFacets = parseAttrFacetQuery(req.query as Record<string, unknown>);
      const minPrice = Number(req.query.minPrice);
      const maxPrice = Number(req.query.maxPrice);
      const sort = String(req.query.sort || 'newest');
      const vip = String(req.query.vip || '') === '1';
      const discounts = String(req.query.discounts || '') === '1';
      const sponsoredOnly = String(req.query.sponsored || '') === '1';
      const marketKind = String(req.query.kind || 'items').trim().toLowerCase();
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(48, Math.max(1, Number(req.query.pageSize) || 24));
      const origin = mediaOrigin();
      const emptyFlag = String(req.query.empty || '') === '1';
      const idsRaw = String(req.query.ids || '').trim();
      const { parseProductIdsParam } = await import('../services/searchGuard.js');
      const parsedIds = parseProductIdsParam(idsRaw);
      const ids = parsedIds.ids;

      if (emptyFlag || parsedIds.empty) {
        return res.json({
          items: [],
          total: 0,
          page,
          pageSize,
          totalPages: 1
        });
      }

      const lane = requestDataLane(req as any);
      const where: any = {
        isAvailable: true,
        // Hide catalog from suspended / wrong-lane sellers (multi-seller storefront).
        AND: [productLaneAnd(lane)],
        ...(filterSellerIds.length === 1
          ? { sellerId: filterSellerIds[0] }
          : filterSellerIds.length > 1
            ? { sellerId: { in: filterSellerIds } }
            : {})
      };

      if (ids.length) {
        where.id = { in: ids };
      } else if (q) {
        const { buildProductSearchOr } = await import('../services/productI18n.js');
        where.OR = buildProductSearchOr(q);
      }

      const { platformCategoryWhere } = await import('../services/categoryTaxonomy.js');

      if (categoryId) {
        const subtree = await categoryIdsInSubtree(categoryId);
        if (!subtree.length) {
          return res.json({ items: [], total: 0, page, pageSize, totalPages: 1 });
        }
        // Match FK products in subtree OR legacy string name of the selected node.
        const selected = await (prisma as any).category.findFirst({
          where: { id: categoryId, ...platformCategoryWhere },
          select: { nameEn: true, nameCkb: true, nameAr: true }
        });
        const nameOr: any[] = [
          { categoryId: { in: subtree } }
        ];
        for (const n of [selected?.nameCkb, selected?.nameEn, selected?.nameAr, category]) {
          const s = String(n || '').trim();
          if (s) nameOr.push({ category: { equals: s, mode: 'insensitive' } });
        }
        where.AND = [...(where.AND || []), { OR: nameOr }];
      } else if (category) {
        // Prefer FK when a leaf shares this display name; else legacy string.
        const named = await (prisma as any).category.findMany({
          where: {
            ...platformCategoryWhere,
            OR: [
              { nameEn: { equals: category, mode: 'insensitive' } },
              { nameCkb: { equals: category, mode: 'insensitive' } },
              { nameAr: { equals: category, mode: 'insensitive' } }
            ]
          },
          select: { id: true, isLeaf: true }
        });
        if (named.length) {
          const leafIds = named.filter((c: any) => c.isLeaf).map((c: any) => c.id);
          const anyIds = named.map((c: any) => c.id);
          const roots = leafIds.length ? leafIds : anyIds;
          const allIds = new Set<string>();
          for (const id of roots) {
            for (const d of await categoryIdsInSubtree(id)) allIds.add(d);
          }
          where.AND = [
            ...(where.AND || []),
            {
              OR: [
                { categoryId: { in: [...allIds] } },
                { category: { equals: category, mode: 'insensitive' } }
              ]
            }
          ];
        } else {
          where.category = { equals: category, mode: 'insensitive' };
        }
      }

      if (brand) where.brand = { contains: brand, mode: 'insensitive' };
      if (material) where.productType = { contains: material, mode: 'insensitive' };
      if (colors.length) {
        where.AND = [
          ...(where.AND || []),
          {
            OR: colors.map((c) => ({ colors: { contains: c, mode: 'insensitive' } }))
          }
        ];
      }
      if (sizes.length) {
        where.AND = [
          ...(where.AND || []),
          {
            OR: sizes.flatMap((sz) => [
              { size: { contains: sz, mode: 'insensitive' } }
            ])
          }
        ];
      }

      for (const facet of attrFacets) {
        const rawVal = facet.value;
        const asString = String(rawVal ?? '').trim();
        const asNum = Number(asString);
        const equalsCandidates: any[] = [{ value: { equals: asString } }];
        if (asString !== '' && Number.isFinite(asNum) && String(asNum) === asString) {
          equalsCandidates.push({ value: { equals: asNum } });
        }
        equalsCandidates.push({ value: { array_contains: asString } });
        where.AND = [
          ...(where.AND || []),
          {
            attributeValues: {
              some: {
                attributeId: facet.attributeId,
                OR: equalsCandidates
              }
            }
          }
        ];
      }

      const relevanceOrder = ids.length > 0 && (sort === 'relevance' || sort === 'newest' || !sort);
      const needsPost =
        colors.length > 0 ||
        sizes.length > 0 ||
        (Number.isFinite(minPrice) && minPrice > 0) ||
        (Number.isFinite(maxPrice) && maxPrice > 0) ||
        discounts ||
        sponsoredOnly ||
        (marketKind && marketKind !== 'items') ||
        sort === 'price_asc' ||
        sort === 'price_desc' ||
        sort === 'discount';
      let orderBy: any = { updatedAt: 'desc' };
      if (sort === 'name') orderBy = { nameEn: 'asc' };

      // Default browse clusters ~100 clones per image ASIN when sorted by updatedAt.
      // Round-robin buckets so home/newest pages show distinct products first.
      const useBrowseDiversity =
        !q &&
        !ids.length &&
        !needsPost &&
        (sort === 'newest' || sort === 'diverse' || !sort);

      const dbTotal = await (prisma as any).product.count({ where });
      let total = dbTotal;
      let rows: any[];

      if (useBrowseDiversity) {
        const light = await (prisma as any).product.findMany({
          where,
          select: { id: true, image: true, nameEn: true },
          orderBy: { updatedAt: 'desc' },
          take: Math.min(Math.max(dbTotal, 1), 8000),
        });
        const cacheKey = `browse:${lane}:${filterSellerId || 'all'}:${categoryId || category || '-'}:${brand || '-'}`;
        const diversifiedIds = cachedDiversifiedIds(cacheKey, light);
        total = diversifiedIds.length;
        const pageIds = diversifiedIds.slice((page - 1) * pageSize, page * pageSize);
        const fetched = pageIds.length
          ? await (prisma as any).product.findMany({
              where: { id: { in: pageIds } },
              include: PRODUCT_VARIANTS_INCLUDE,
            })
          : [];
        const byId = new Map(fetched.map((p: any) => [p.id, p]));
        rows = pageIds.map((id) => byId.get(id)).filter(Boolean);
      } else if (q) {
        // Text search: clone-heavy demo catalogs fill a naive take:400 with one ASIN.
        // Diversify candidate ids first, then hydrate + rank.
        const light = await (prisma as any).product.findMany({
          where,
          select: { id: true, image: true, nameEn: true },
          orderBy: { updatedAt: 'desc' },
          take: Math.min(Math.max(dbTotal, 1), 8000),
        });
        const candidateIds = diversifyRoundRobinIds(light).slice(0, Math.min(400, pageSize * 16));
        const fetched = candidateIds.length
          ? await (prisma as any).product.findMany({
              where: { id: { in: candidateIds } },
              include: PRODUCT_VARIANTS_INCLUDE,
            })
          : [];
        const byId = new Map(fetched.map((p: any) => [p.id, p]));
        rows = candidateIds.map((id) => byId.get(id)).filter(Boolean);
      } else {
        rows = await (prisma as any).product.findMany({
          where,
          include: PRODUCT_VARIANTS_INCLUDE,
          orderBy: relevanceOrder ? { id: 'asc' } : orderBy,
          skip: ids.length || needsPost ? 0 : (page - 1) * pageSize,
          take: ids.length
            ? Math.min(48, ids.length)
            : needsPost
              ? Math.min(400, pageSize * 16)
              : pageSize,
        });
      }

      const lang = requestLocale(req);
      let items = rows.map((p: any) => toPublicProduct(p, origin, undefined, lang));

      const colorBlob = (p: any) => {
        const optBits = Array.isArray(p.colorOptions)
          ? p.colorOptions
              .map((o: any) => {
                if (!o || typeof o !== 'object') return String(o || '');
                return [o.slug, o.nameEn, o.nameCkb, o.nameAr, o.hex]
                  .map((x) => String(x || '').trim())
                  .filter(Boolean)
                  .join(' ');
              })
              .join(' ')
          : '';
        const variantColors = (p.variants || [])
          .map((v: any) => String(v.color || v.colorName || '').trim())
          .filter(Boolean)
          .join(' ');
        return `${p.colors || ''} ${optBits} ${variantColors}`.toLowerCase();
      };
      const sizeBlob = (p: any) => {
        const fromVariants = (p.variants || [])
          .map((v: any) => String(v.size || ''))
          .join(' ');
        return `${p.size || ''} ${fromVariants}`.toLowerCase();
      };

      if (colors.length) {
        const want = colors.map((c) => c.toLowerCase());
        items = items.filter((p: any) => {
          const blob = colorBlob(p);
          return want.some((c) => blob.includes(c));
        });
      }
      if (sizes.length) {
        const want = sizes.map((s) => s.toLowerCase());
        items = items.filter((p: any) => {
          const blob = sizeBlob(p);
          return want.some((s) => blob.includes(s));
        });
      }
      if (Number.isFinite(minPrice) && minPrice > 0) {
        items = items.filter((p: any) => p.price >= minPrice);
      }
      if (Number.isFinite(maxPrice) && maxPrice > 0) {
        items = items.filter((p: any) => p.price <= maxPrice);
      }
      if (discounts) {
        items = items.filter((p: any) => p.discountPercent > 0);
      }

      // Preserve hybrid / client id rank order.
      if (ids.length && relevanceOrder) {
        const order = new Map(ids.map((id, i) => [id, i]));
        items = [...items].sort((a: any, b: any) => {
          const ai = order.has(a.id) ? (order.get(a.id) as number) : 9999;
          const bi = order.has(b.id) ? (order.get(b.id) as number) : 9999;
          return ai - bi;
        });
      }

      // Relevance rank when text-searching (synonyms / multi-token).
      if (q && !ids.length) {
        const { scoreCatalogMatch, bm25Rank, rrfMerge } = await import('../services/productI18n.js');
        // Ranker ids are internal UUIDs; public cards use LC SKU — map both ways.
        const uuidToPublic = new Map<string, string>();
        for (const p of rows) {
          const pub = publicProductId(p) || String(p?.variants?.[0]?.sku || p.id);
          uuidToPublic.set(String(p.id), pub);
        }
        const catalogRows = rows.map((p: any) => ({
          id: p.id,
          sku: p.variants?.[0]?.sku || '',
          name: p.nameEn || '',
          nameCkb: p.nameCkb || '',
          nameAr: p.nameAr || '',
          brand: p.brand || '',
          category: p.category || '',
          type: p.productType || '',
          colors: p.colors || '',
          size: p.size || '',
          summary: p.summary || '',
          model: p.productModel || '',
          searchDocument: p.searchDocument || ''
        }));
        const lexical = scoreCatalogMatch(q, catalogRows);
        const bm25 = bm25Rank(q, catalogRows);
        // Keep a wide fused pool (not RESULT_LIMIT=24) so ASIN round-robin can
        // still surface distinct titles after clone-heavy lexical ties.
        const fuseLimit = Math.min(400, Math.max(pageSize * 16, 96));
        const fused = rrfMerge(
          [lexical.map((r) => r.id), bm25.map((r) => r.id)],
          fuseLimit
        );
        const order = new Map<string, number>();
        fused.forEach((uuid, i) => {
          order.set(uuid, i);
          const pub = uuidToPublic.get(uuid);
          if (pub) order.set(pub, i);
        });
        // Drop Prisma `contains` false positives (e.g. q=phone ⊂ Headphones) not ranked by lexical/BM25.
        items = items.filter((p: any) => order.has(p.id));
        items = [...items].sort((a: any, b: any) => {
          const ai = order.has(a.id) ? (order.get(a.id) as number) : 9999;
          const bi = order.has(b.id) ? (order.get(b.id) as number) : 9999;
          return ai - bi;
        });
        // Demo seed repeats ~N SKUs per image ASIN — round-robin so page 1 isn't one clone stack.
        items = diversifyPublicProducts(items);
      }

      if (sort === 'price_asc') {
        items = [...items].sort((a: any, b: any) => (a.price || 0) - (b.price || 0));
      } else if (sort === 'price_desc') {
        items = [...items].sort((a: any, b: any) => (b.price || 0) - (a.price || 0));
      } else if (sort === 'discount') {
        items = [...items].sort(
          (a: any, b: any) => (b.discountPercent || 0) - (a.discountPercent || 0)
        );
      }
      if (vip) {
        items = [...items].sort((a: any, b: any) => b.price - a.price);
      }

      // Paid placements: tag + inject so SEARCH_SPONSORED / FEED ads surface even when
      // they wouldn't match the organic query page. Map keys are UUID + public LC SKU.
      try {
        const { sponsoredProductIds, earlyDealProductIds } = await import('../services/promotions.js');
        const { hasBuyerMarketPlus } = await import('../services/entitlements.js');
        const kinds: any[] = q
          ? ['SEARCH_SPONSORED', 'BUMP', 'FEED_SPONSORED']
          : categoryId || category
            ? ['CATEGORY_PIN', 'BUMP', 'FEED_SPONSORED']
            : ['FEED_SPONSORED', 'BUMP'];
        const sponsored = await sponsoredProductIds(kinds);
        if (sponsored.size) {
          const present = new Set(items.map((p: any) => String(p.id || '')));
          const uuidRe =
            /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
          const uuidKeys = [...sponsored.keys()].filter((k) => uuidRe.test(k));
          const toInject = uuidKeys.filter((uuid) => {
            if (present.has(uuid)) return false;
            // Covered already if its public LC id is on the page
            for (const [k, v] of sponsored) {
              if (k === uuid || uuidRe.test(k)) continue;
              const meta = sponsored.get(uuid);
              if (meta && v.kind === meta.kind && v.priority === meta.priority && present.has(k)) {
                return false;
              }
            }
            return true;
          });
          if (toInject.length) {
            const extraRows = await (prisma as any).product.findMany({
              where: {
                id: { in: toInject.slice(0, 12) },
                isAvailable: true,
                AND: [productLaneAnd(lane)]
              },
              include: PRODUCT_VARIANTS_INCLUDE
            });
            const extras = extraRows.map((p: any) =>
              toPublicProduct(p, origin, undefined, lang)
            );
            extras.sort((a: any, b: any) => {
              const am = sponsored.get(String(a.id));
              const bm = sponsored.get(String(b.id));
              return (Number(bm?.priority) || 0) - (Number(am?.priority) || 0);
            });
            items = [...extras, ...items];
          }

          items = items.map((p: any) => {
            const hit = sponsored.get(String(p.id));
            return hit
              ? {
                  ...p,
                  sponsored: true,
                  sponsoredKind: hit.kind,
                  sponsoredPriority: hit.priority
                }
              : { ...p, sponsored: false };
          });
          items = [...items].sort((a: any, b: any) => {
            const ap = a.sponsored ? Number(a.sponsoredPriority) || 1 : 0;
            const bp = b.sponsored ? Number(b.sponsoredPriority) || 1 : 0;
            if (bp !== ap) return bp - ap;
            return 0;
          });
        }
        const buyerId = String((req as any).buyer?.id || '').trim();
        const plus = await hasBuyerMarketPlus(buyerId || null);
        if (!plus) {
          const early = await earlyDealProductIds();
          if (early.size) {
            items = items.filter((p: any) => !early.has(String(p.id)));
          }
        }
      } catch {
        /* promotions optional */
      }

      if (sponsoredOnly) {
        let tagged = items.filter((p: any) => p.sponsored === true);
        if (!tagged.length) {
          // Soft fallback when no paid placements yet — surface deals as sponsored.
          tagged = items
            .filter((p: any) => Number(p.discountPercent) > 0)
            .slice(0, 60)
            .map((p: any) => ({ ...p, sponsored: true }));
        }
        items = tagged;
      }

      if (marketKind && marketKind !== 'items') {
        const blobOf = (p: any) =>
          [
            p.category,
            p.categorySlug,
            p.productType,
            p.material,
            p.nameEn,
            p.nameCkb,
            p.nameAr,
            p.brand,
            p.summary
          ]
            .map((x) => String(x || '').toLowerCase())
            .join(' ');
        const hit = (p: any, keys: RegExp[]) => {
          const b = blobOf(p);
          return keys.some((re) => re.test(b));
        };
        if (marketKind === 'gift_cards') {
          items = items.filter((p: any) =>
            hit(p, [/gift\s*card/, /voucher/, /گیفت/, /بطاقة\s*هدي/])
          );
        } else if (marketKind === 'digital_cards') {
          items = items.filter((p: any) =>
            hit(p, [
              /digital/,
              /top\s*-?\s*up/,
              /itunes/,
              /google\s*play/,
              /steam/,
              /playstation/,
              /xbox/,
              /pubg/,
              /freefire/,
              /digita/,
              /کارت.*دیجیتاڵ/,
              /بطاقة\s*رقمية/
            ])
          );
        } else if (marketKind === 'games') {
          items = items.filter((p: any) =>
            hit(p, [/game/, /gaming/, /toys-games/, /یاری/, /گەیم/, /ألعاب/])
          );
        }
      }

      if (needsPost || q || ids.length) {
        total = items.length;
        const start = (page - 1) * pageSize;
        items = items.slice(start, start + pageSize);
      }

      res.json({
        items,
        total,
        page,
        pageSize,
        totalPages: Math.max(1, Math.ceil(total / pageSize))
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list products.' });
    }
  }

  static async getProduct(req: Request, res: Response) {
    try {
      const orgId = await resolveStorefrontOrgId();
      if (!orgId) {
        return res.status(503).json({ error: 'Storefront organization is not configured.', errorKey: 'err_storefront_org' });
      }
      const { id } = req.params;
      const qtyHint = Number(req.query.qty);
      const lane = requestDataLane(req as any);
      // Marketplace: resolve by public LC SKU or legacy UUID.
      const product = await findProductByPublicRef(id, {
        where: {
          isAvailable: true,
          AND: [productLaneAnd(lane)]
        },
        include: PRODUCT_VARIANTS_INCLUDE
      });
      if (!product) return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      const internalId = String(product.id);
      const ownerId = String(product.sellerId || orgId);
      if (product.sellerId) {
        const seller = await prisma.seller.findUnique({
          where: { id: String(product.sellerId) },
          select: { isActive: true, dataLane: true }
        });
        if (!seller || !seller.isActive || String(seller.dataLane || 'PUBLIC') !== lane) {
          return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
        }
      } else if (lane !== 'PUBLIC') {
        return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      }
      const settings = await loadOrgSettingsMap(ownerId);
      if (String(settings.get('sysStorePaused') || '').toLowerCase() === 'true') {
        return res.status(503).json({ error: 'Store is paused.', errorKey: 'err_store_paused', storePaused: true });
      }
      const origin = mediaOrigin();
      const agg = await (prisma as any).productReview.aggregate({
        where: { productId: internalId },
        _avg: { rating: true },
        _count: { _all: true }
      });
      res.json({
        ...toPublicProduct(product, origin, qtyHint, requestLocale(req)),
        ratingAvg: agg._avg?.rating ? Math.round(Number(agg._avg.rating) * 10) / 10 : null,
        reviewCount: Number(agg._count?._all || 0)
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load product.' });
    }
  }

  static async listReviews(req: StorefrontRequest, res: Response) {
    try {
      const productRef = String(req.params.id || '').trim();
      const product = await findProductByPublicRef(productRef, {
        where: { isAvailable: true, AND: [productLaneAnd(requestDataLane(req as any))] },
        select: { id: true, sellerId: true }
      });
      if (!product) return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      const productId = String(product.id);
      const sellerId = product.sellerId || (await resolveStorefrontOrgId());

      const rows = await (prisma as any).productReview.findMany({
        where: { productId },
        orderBy: { createdAt: 'desc' },
        take: 40,
        include: { buyer: { select: { name: true } } }
      });
      const agg = await (prisma as any).productReview.aggregate({
        where: { productId },
        _avg: { rating: true },
        _count: { _all: true }
      });

      let canReview = false;
      let myReviewId: string | null = null;
      if (req.buyer?.id) {
        canReview = await buyerPurchasedProduct(req, sellerId, productId);
        const mine = rows.find((r: any) => r.buyerId === req.buyer!.id);
        if (mine) {
          myReviewId = mine.id;
          canReview = true; // allow edit of own review
        }
      }

      res.json({
        ratingAvg: agg._avg?.rating ? Math.round(Number(agg._avg.rating) * 10) / 10 : null,
        reviewCount: Number(agg._count?._all || 0),
        canReview,
        myReviewId,
        items: rows.map((r: any) => ({
          id: r.id,
          rating: r.rating,
          comment: r.comment,
          buyerName: maskBuyerName(r.buyer?.name || 'Buyer'),
          createdAt: r.createdAt,
          mine: Boolean(req.buyer?.id && r.buyerId === req.buyer.id)
        }))
      });
    } catch (err: any) {
      console.error('[storefront.listReviews]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list reviews.' });
    }
  }

  static async upsertReview(req: StorefrontRequest, res: Response) {
    try {
      const productRef = String(req.params.id || '').trim();
      const rating = Math.round(Number(req.body?.rating) || 0);
      const comment = String(req.body?.comment || '').trim().slice(0, 500);
      if (rating < 1 || rating > 5) {
        return res.status(400).json({
          error: 'Rating must be 1–5.',
          errorKey: 'err_review_rating'
        });
      }
      if (comment.length > 0 && comment.length < 2) {
        return res.status(400).json({
          error: 'Please write a short review.',
          errorKey: 'err_review_comment'
        });
      }

      const product = await findProductByPublicRef(productRef, {
        where: { isAvailable: true },
        select: { id: true, sellerId: true }
      });
      if (!product) return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      const productId = String(product.id);
      const sellerId = product.sellerId || (await resolveStorefrontOrgId());

      const purchased = await buyerPurchasedProduct(req, sellerId, productId);
      if (!purchased) {
        return res.status(403).json({
          error: 'You can review products after purchasing them.',
          errorKey: 'err_review_not_purchased'
        });
      }

      const review = await (prisma as any).productReview.upsert({
        where: {
          buyerId_productId: { buyerId: req.buyer!.id, productId }
        },
        create: {
          buyerId: req.buyer!.id,
          productId,
          rating,
          comment
        },
        update: { rating, comment }
      });

      res.json({
        ok: true,
        review: {
          id: review.id,
          rating: review.rating,
          comment: review.comment,
          createdAt: review.createdAt
        }
      });
    } catch (err: any) {
      console.error('[storefront.upsertReview]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to save review.' });
    }
  }

  static async listCategories(req: Request, res: Response) {
    try {
      try {
        const {
          ensurePlatformTaxonomy,
          listPlatformCategories,
          buildCategoryTree,
          filterCategoriesWithProducts
        } = await import('../services/categoryTaxonomy.js');
        await ensurePlatformTaxonomy();
        const categories = await listPlatformCategories();

        if (categories.length) {
          // Hide empty using products from any seller (marketplace browse).
          // Pass ?all=1 only for internal debugging.
          const showAll =
            String(req.query.all || '') === '1' ||
            String(req.query.all || '').toLowerCase() === 'true';
          const lane = requestDataLane(req as any);
          const visible = showAll
            ? categories
            : await filterCategoriesWithProducts(null, categories, lane);

          // If nothing matched taxonomy (legacy string categories / missing categoryId),
          // do not return [] — fall through to string fallback below.
          if (visible.length) {
            const asTree =
              String(req.query.tree || '') === '1' ||
              String(req.query.tree || '').toLowerCase() === 'true';
            if (asTree) {
              return res.json(buildCategoryTree(visible));
            }
            return res.json(
              visible.map((c: any) => {
                const i18n = categoryPublicFields(c.nameEn || c.nameCkb || c.name);
                return {
                  id: c.id,
                  name: i18n.nameCkb,
                  nameEn: i18n.nameEn !== (c.nameEn || c.name) ? i18n.nameEn : (c.nameEn || i18n.nameEn),
                  nameCkb: c.nameCkb && c.nameCkb !== c.nameEn ? c.nameCkb : i18n.nameCkb,
                  nameAr: c.nameAr && c.nameAr !== c.nameEn ? c.nameAr : i18n.nameAr,
                  parentId: c.parentId || null,
                  slug: c.slug || null,
                  level: c.level ?? 1,
                  isLeaf: Boolean(c.isLeaf)
                };
              })
            );
          }
        }
      } catch (inner: any) {
        console.error('[storefront.listCategories] taxonomy', inner?.message || inner);
      }

      // Fallback: distinct product.category strings across marketplace (lane-scoped)
      const lane = requestDataLane(req as any);
      const products = await (prisma as any).product.findMany({
        where: { isAvailable: true, AND: [productLaneAnd(lane)] },
        select: { category: true },
        distinct: ['category']
      });
      res.json(
        products
          .map((p: any) => String(p.category || '').trim())
          .filter(Boolean)
          .map((name: string) => {
            const i18n = categoryPublicFields(name);
            return {
            id: name,
            name: i18n.nameCkb,
            nameEn: i18n.nameEn,
            nameCkb: i18n.nameCkb,
            nameAr: i18n.nameAr,
            parentId: null,
            slug: null,
            level: 1,
            isLeaf: true
            };
          })
      );
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list categories.' });
    }
  }

  static async listCategoryAttributes(req: Request, res: Response) {
    try {
      const categoryId = String(req.params.id || '').trim();
      const { platformCategoryWhere, mapAttributePublic } = await import(
        '../services/categoryTaxonomy.js'
      );
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true, isLeaf: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      const attrs = await (prisma as any).categoryAttribute.findMany({
        where: { categoryId },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }]
      });
      res.json(attrs.map(mapAttributePublic));
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list attributes.' });
    }
  }

  static async discovery(req: Request, res: Response) {
    try {
      const orgId = await resolveStorefrontOrgId();
      if (!orgId) {
        return res.status(503).json({ error: 'Storefront organization is not configured.', errorKey: 'err_storefront_org' });
      }
      const origin = mediaOrigin();
      const settings = await loadOrgSettingsMap(orgId);
      const brand = settings.get('companyName') || ENV.OTP_BRAND_NAME || 'Lani';

      // Marketplace-wide catalog for merchandising rails (diversify ASIN clone buckets).
      const lane = requestDataLane(req as any);
      const products = await (prisma as any).product.findMany({
        where: { isAvailable: true, AND: [productLaneAnd(lane)] },
        include: PRODUCT_VARIANTS_INCLUDE,
        orderBy: { updatedAt: 'desc' },
        take: 400
      });
      const mapped = diversifyPublicProducts(
        products.map((p: any) => toPublicProduct(p, origin, undefined, requestLocale(req))),
      );

      // Tag feed-sponsored / bump products so Home "Sponsored" rail uses paid placements.
      try {
        const { sponsoredProductIds } = await import('../services/promotions.js');
        const sponsored = await sponsoredProductIds(['FEED_SPONSORED', 'BUMP', 'SEARCH_SPONSORED']);
        if (sponsored.size) {
          for (let i = 0; i < mapped.length; i++) {
            const hit = sponsored.get(String(mapped[i].id));
            if (hit) {
              mapped[i] = {
                ...mapped[i],
                sponsored: true,
                sponsoredKind: hit.kind,
                sponsoredPriority: hit.priority
              };
            }
          }
          mapped.sort((a: any, b: any) => {
            const ap = a.sponsored ? Number(a.sponsoredPriority) || 1 : 0;
            const bp = b.sponsored ? Number(b.sponsoredPriority) || 1 : 0;
            if (bp !== ap) return bp - ap;
            return 0;
          });
        }
      } catch {
        /* optional */
      }

      // Materials: only real productType values from catalog (no fake list)
      const materialNames: string[] = Array.from(
        new Set(
          products
            .map((p: any) => String(p.productType || '').trim())
            .filter((n: string) => n.length > 0)
        )
      ).slice(0, 16) as string[];

      const materialCards = materialNames.map((name: string, i: number) => {
        const sample = mapped.find((p: any) => p.material === name) || mapped[i] || null;
        return {
          id: `mat-${encodeURIComponent(name)}`,
          name,
          image: sample?.image || null
        };
      });

      // VIP: top retail by price among in-stock items (real catalog ranking)
      const vip = [...mapped]
        .filter((p: any) => p.inStock)
        .sort((a: any, b: any) => b.price - a.price)
        .slice(0, 12);

      // Collections: one card per real category that has products
      const byCategory = new Map<string, any[]>();
      for (const p of mapped) {
        const key = String(p.category || '').trim() || 'General';
        if (!byCategory.has(key)) byCategory.set(key, []);
        byCategory.get(key)!.push(p);
      }

      const loc = requestLocale(req);
      const countPhrase = (n: number, kind: 'products' | 'deals') => {
        if (kind === 'deals') {
          if (loc === 'ckb') return `${n} داشکاندن`;
          if (loc === 'ar') return `${n} عروض`;
          return `${n} deals`;
        }
        if (loc === 'ckb') return `${n} بەرهەم`;
        if (loc === 'ar') return `${n} منتجات`;
        return `${n} products`;
      };

      const collections = Array.from(byCategory.entries())
        .sort((a, b) => b[1].length - a[1].length)
        .slice(0, 8)
        .map(([category, items], idx) => {
          const catRow = null as any;
          void catRow;
          void idx;
          const i18n = CATEGORY_I18N[category.toLowerCase()] || null;
          return {
            id: `cat-${encodeURIComponent(category)}`,
            title: i18n?.en || category,
            titleCkb: i18n?.ckb || category,
            titleAr: i18n?.ar || category,
            subtitle: countPhrase(items.length, 'products'),
            image: items[0]?.image || null,
            filter: { category }
          };
        });

      // Discount rail as a real collection only if discounted products exist
      const discounted = mapped.filter((p: any) => p.discountPercent > 0);
      if (discounted.length) {
        collections.unshift({
          id: 'discounts',
          title: 'Top Discounts',
          titleCkb: 'باشترین داشکاندنەکان',
          titleAr: 'أفضل الخصومات',
          subtitle: countPhrase(discounted.length, 'deals'),
          image: discounted[0]?.image || null,
          filter: { discounts: true } as any
        });
      }

      // Stores: only from settings.storeBranches JSON (no hardcoded branches)
      let stores: any[] = [];
      const branchesRaw = settings.get('storeBranches');
      if (branchesRaw) {
        try {
          const parsed = JSON.parse(branchesRaw);
          if (Array.isArray(parsed)) {
            stores = parsed
              .filter((s: any) => s && (s.name || s.nameCkb))
              .map((s: any, i: number) => {
                const geo = coordsPayload({
                  latitude: s.latitude ?? s.lat,
                  longitude: s.longitude ?? s.lng ?? s.lon
                });
                return {
                  id: String(s.id || `store-${i}`),
                  name: String(s.name || s.nameCkb || ''),
                  nameCkb: String(s.nameCkb || s.name || ''),
                  address: String(s.address || ''),
                  latitude: geo.latitude,
                  longitude: geo.longitude,
                  image: s.image
                    ? signMediaAbsoluteUrl(String(s.image), origin)
                    : mapped[i % Math.max(mapped.length, 1)]?.image || null
                };
              });
          }
        } catch {
          stores = [];
        }
      }

      // Price hints from real price distribution
      const prices = mapped.map((p: any) => p.price).filter((n: number) => n > 0).sort((a: number, b: number) => a - b);
      const priceHints: any[] = [];
      if (prices.length) {
        const p25 = prices[Math.floor(prices.length * 0.25)] || prices[0];
        const p50 = prices[Math.floor(prices.length * 0.5)] || prices[0];
        const p75 = prices[Math.floor(prices.length * 0.75)] || prices[prices.length - 1];
        priceHints.push(
          { id: 'low', label: `Under ${Math.round(p25).toLocaleString()}`, maxPrice: p25 },
          { id: 'mid', label: `${Math.round(p25).toLocaleString()} – ${Math.round(p75).toLocaleString()}`, minPrice: p25, maxPrice: p75 },
          { id: 'high', label: `${Math.round(p75).toLocaleString()}+`, minPrice: p75 }
        );
        // silence unused mid marker
        void p50;
      }

      // Real marketplace suppliers (seller IDs — not brand-name fake ids)
      const sellerRows = await prisma.seller.findMany({
        where: sellerLaneWhere(lane, { isActive: true }),
        orderBy: { name: 'asc' },
        take: 24
      });
      const suppliers = [];
      for (const s of sellerRows) {
        const map = await loadOrgSettingsMap(s.id);
        const logoAbs = resolveSellerLogoUrl(map.get('companyLogo'));
        const productCount = await prisma.product.count({
          where: { sellerId: s.id, isAvailable: true }
        });
        const names = sellerPublicNames(map, s.name, requestLocale(req));
        suppliers.push({
          id: s.id,
          ...names,
          image: logoAbs,
          logo: logoAbs,
          productCount
        });
      }

      res.json({
        brand,
        materials: materialCards,
        suppliers,
        vip,
        collections,
        stores,
        priceHints,
        featured: mapped.slice(0, 12),
        earlyDealsUnlocked: await (async () => {
          try {
            const { hasBuyerMarketPlus } = await import('../services/entitlements.js');
            return hasBuyerMarketPlus(String((req as any).buyer?.id || '') || null);
          } catch {
            return false;
          }
        })()
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load discovery.' });
    }
  }

  static async register(req: Request, res: Response) {
    try {
      const name = String(req.body?.name || '').trim();
      const email = String(req.body?.email || '').trim().toLowerCase() || null;
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = phoneRaw ? iraqPhoneNormalize(phoneRaw) : null;
      const password = String(req.body?.password || '');
      const otpCode = String(req.body?.code || req.body?.otp || '').trim();

      if (!name || name.length < 2) {
        return res.status(400).json({ error: 'Name is required.', errorKey: 'err_name_required' });
      }
      if (!phone || phone.length < 12) {
        return res.status(400).json({
          error: 'Valid Iraq phone is required for registration.',
          errorKey: 'required'
        });
      }
      if (password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters.', errorKey: 'err_password_min_6' });
      }
      if (!otpCode || otpCode.length < 4) {
        return res.status(400).json({
          error: 'Verification code is required.',
          errorKey: 'err_otp_invalid'
        });
      }

      const otpOk = await consumePhoneOtpCode(phone, otpCode);
      if (!otpOk) {
        return res.status(400).json({
          error: 'Invalid or expired code.',
          errorKey: 'err_otp_invalid'
        });
      }

      if (email) {
        const exists = await (prisma as any).buyer.findUnique({ where: { email } });
        if (exists) return res.status(409).json({ error: 'Email already registered.', errorKey: 'err_email_registered' });
      }
      const phoneExists = await (prisma as any).buyer.findUnique({ where: { phone } });
      if (phoneExists) {
        return res.status(409).json({ error: 'Phone already registered.', errorKey: 'err_phone_taken' });
      }

      const buyer = await (prisma as any).buyer.create({
        data: {
          name,
          email,
          phone,
          phoneVerified: true,
          phoneVerifiedAt: new Date(),
          passwordHash: await bcrypt.hash(password, 12)
        }
      });

      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.status(201).json({ status: 'ok', ...tokens });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Registration failed.' });
    }
  }

  /** Start phone verification before creating a buyer account. OTPIQ WhatsApp, then SMS. */
  static async sendRegisterOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({
          error: 'Valid phone is required.',
          errorKey: 'required'
        });
      }
      const exists = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] }
      });
      if (exists) {
        return res.status(409).json({
          error: 'Phone already registered.',
          errorKey: 'err_phone_taken'
        });
      }
      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: req.body?.app || 'buyer',
        purpose: 'signup'
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        sent: true,
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
        ...debugCodeField(started.debugCode)
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: 'Failed to send code.',
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Legacy VerifySpeed complete — permanently disabled (OTPIQ codes only). */
  static async completeRegisterPhoneVerify(_req: Request, res: Response) {
    return res.status(410).json({
      error: 'VerifySpeed is disabled. Enter the code from WhatsApp or the text message.',
      errorKey: 'err_verifyspeed_disabled'
    });
  }

  /** Buyer phone sign-in start. OTPIQ WhatsApp, then SMS. */
  static async sendLoginOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
      }
      const buyer = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] }
      });
      if (!buyer || !buyer.isActive) {
        return res.status(404).json({
          error: 'No account found for this phone.',
          errorKey: 'err_phone_not_registered'
        });
      }
      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: 'buyer',
        purpose: 'login'
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
        ...debugCodeField(started.debugCode)
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: 'Failed to start login verify.',
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Buyer phone sign-in complete (OTPIQ code). */
  static async verifyLoginOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      const code = String(req.body?.code || req.body?.otp || '').trim();

      if (!phone) {
        return res.status(400).json({ error: 'Phone required', errorKey: 'required' });
      }

      if (!code) {
        return res.status(400).json({ error: 'Code required', errorKey: 'err_otp_required' });
      }
      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({ error: 'Invalid or expired code.', errorKey: 'err_otp_invalid' });
      }
      let buyer = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] }
      });
      if (!buyer || !buyer.isActive) {
        return res.status(404).json({
          error: 'No account found for this phone.',
          errorKey: 'err_phone_not_registered'
        });
      }
      if (!buyer.phoneVerified || buyer.phone !== phone) {
        buyer = await (prisma as any).buyer.update({
          where: { id: buyer.id },
          data: {
            phone,
            phoneVerified: true,
            phoneVerifiedAt: new Date(),
          },
        });
      }
      if (await maybeBuyerMfaChallenge(buyer, res)) return;
      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.json({ status: 'ok', ...tokens });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: 'Login failed',
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Complete buyer authenticator 2FA after password / phone sign-in. */
  static async verifyLogin2fa(req: Request, res: Response) {
    try {
      const mfaToken = String(req.body?.mfaToken || req.body?.challengeId || '').trim();
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      const buyerId = readBuyerMfaToken(mfaToken);
      if (!buyerId) {
        return res.status(400).json({
          error: '2FA challenge expired. Sign in again.',
          errorKey: 'err_2fa_expired'
        });
      }
      if (!code) {
        return res.status(400).json({
          error: 'Authenticator code required',
          errorKey: 'err_totp_required'
        });
      }
      const buyer = await (prisma as any).buyer.findUnique({ where: { id: buyerId } });
      if (!buyer || !buyer.isActive) {
        return res.status(404).json({
          error: 'No account found',
          errorKey: 'err_phone_not_registered'
        });
      }
      if (!(buyer.mfaEnabled && buyer.mfaSecret)) {
        return res.status(400).json({
          error: 'Authenticator is not enabled',
          errorKey: 'err_authenticator_unavailable'
        });
      }
      const { verifyTotpCode } = await import('../services/totpService.js');
      if (!verifyTotpCode(buyer.mfaSecret, code)) {
        return res.status(401).json({
          error: 'Invalid authenticator code',
          errorKey: 'err_totp_invalid'
        });
      }
      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.json({ status: 'ok', ...tokens });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: '2FA failed',
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Begin authenticator enrollment (stores secret; confirm to enable). */
  static async totpSetup(req: StorefrontRequest, res: Response) {
    try {
      if (!req.buyer?.id) {
        return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      }
      const { generateTotpSecret, totpUri } = await import('../services/totpService.js');
      const secret = generateTotpSecret();
      const buyer = await (prisma as any).buyer.update({
        where: { id: req.buyer.id },
        data: { mfaSecret: secret, mfaEnabled: false }
      });
      const label = buyer.email || buyer.phone || buyer.name || 'buyer';
      res.json({
        status: 'ok',
        secret,
        otpauthUrl: totpUri(secret, label)
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'TOTP setup failed' });
    }
  }

  static async totpConfirm(req: StorefrontRequest, res: Response) {
    try {
      if (!req.buyer?.id) {
        return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      }
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      const row = await (prisma as any).buyer.findUnique({ where: { id: req.buyer.id } });
      if (!row?.mfaSecret) {
        return res.status(400).json({ error: 'Setup TOTP first', errorKey: 'err_totp_setup_first' });
      }
      const { verifyTotpCode } = await import('../services/totpService.js');
      if (!verifyTotpCode(row.mfaSecret, code)) {
        return res.status(401).json({ error: 'Invalid authenticator code', errorKey: 'err_totp_invalid' });
      }
      await (prisma as any).buyer.update({
        where: { id: req.buyer.id },
        data: { mfaEnabled: true }
      });
      res.json({ status: 'ok', mfaEnabled: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'TOTP confirm failed' });
    }
  }

  static async totpDisable(req: StorefrontRequest, res: Response) {
    try {
      if (!req.buyer?.id) {
        return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      }
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      const password = String(req.body?.password || '');
      const row = await (prisma as any).buyer.findUnique({ where: { id: req.buyer.id } });
      if (!row) {
        return res.status(404).json({ error: 'Not found', errorKey: 'err_unauthorized' });
      }
      if (row.mfaEnabled && row.mfaSecret) {
        const { verifyTotpCode } = await import('../services/totpService.js');
        if (!code || !verifyTotpCode(row.mfaSecret, code)) {
          return res.status(401).json({ error: 'Invalid authenticator code', errorKey: 'err_totp_invalid' });
        }
      }
      if (row.passwordHash && password) {
        const ok = await bcrypt.compare(password, row.passwordHash);
        if (!ok) {
          return res.status(401).json({
            error: 'Current password is incorrect',
            errorKey: 'err_current_password_invalid'
          });
        }
      }
      await (prisma as any).buyer.update({
        where: { id: req.buyer.id },
        data: { mfaEnabled: false, mfaSecret: null }
      });
      res.json({ status: 'ok', mfaEnabled: false });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'TOTP disable failed' });
    }
  }

  static async login(req: Request, res: Response) {
    try {
      const identifier = String(
        req.body?.identifier || req.body?.email || req.body?.phone || req.body?.phoneNumber || ''
      ).trim();
      const password = String(req.body?.password || '');

      if (!identifier || !password) {
        return res.status(400).json({ error: 'Identifier and password are required.', errorKey: 'err_identifier_password_required' });
      }

      const email = identifier.includes('@') ? identifier.toLowerCase() : null;
      const phone = email ? null : iraqPhoneNormalize(identifier);

      const buyer = await (prisma as any).buyer.findFirst({
        where: email ? { email } : { phone: phone || identifier }
      });

      if (!buyer || !buyer.passwordHash) {
        return res.status(401).json({ error: 'Invalid credentials', errorKey: 'err_invalid_credentials' });
      }
      if (!buyer.isActive) {
        return res.status(403).json({ error: 'Account is disabled.', errorKey: 'err_account_disabled' });
      }

      const ok = await bcrypt.compare(password, buyer.passwordHash);
      if (!ok) return res.status(401).json({ error: 'Invalid credentials', errorKey: 'err_invalid_credentials' });

      if (await maybeBuyerMfaChallenge(buyer, res)) return;
      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.json({ status: 'ok', ...tokens });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Login failed.' });
    }
  }

  /** Google Sign-In: verify ID token, find-or-create buyer, same token shape as password login. */
  static async loginWithGoogle(req: Request, res: Response) {
    try {
      if (!ENV.GOOGLE_OAUTH_CLIENT_IDS.length) {
        return res.status(503).json({
          error: 'Google login is not configured.',
          errorKey: 'err_google_login_disabled'
        });
      }

      const idToken = String(req.body?.idToken || '').trim();
      if (!idToken) {
        return res.status(400).json({
          error: 'idToken is required.',
          errorKey: 'err_google_token_invalid'
        });
      }

      let claims;
      try {
        claims = await verifyGoogleIdToken(idToken);
      } catch {
        return res.status(401).json({
          error: 'Invalid Google token.',
          errorKey: 'err_google_token_invalid'
        });
      }

      let buyer = await (prisma as any).buyer.findUnique({
        where: { googleSub: claims.sub }
      });

      // Soft-deleted / disabled rows must not keep googleSub forever — that
      // blocks Google Sign-In for the same person on a live account.
      if (buyer && buyer.isActive === false) {
        await (prisma as any).buyer.update({
          where: { id: buyer.id },
          data: { googleSub: null }
        });
        buyer = null;
      }

      if (!buyer) {
        buyer = await (prisma as any).buyer.findFirst({
          where: {
            email: { equals: claims.email, mode: 'insensitive' },
            isActive: true
          }
        });
        if (buyer) {
          const link = decideGoogleEmailLink(buyer, claims.sub);
          if (link !== 'link') {
            return res.status(409).json({
              error: 'This email is already registered. Sign in with your password.',
              errorKey: 'err_email_registered'
            });
          }
          const patch: Record<string, unknown> = { googleSub: claims.sub };
          if (!String(buyer.name || '').trim() && claims.name) {
            patch.name = claims.name;
          }
          buyer = await (prisma as any).buyer.update({
            where: { id: buyer.id },
            data: patch
          });
        }
      }

      if (!buyer) {
        const localPart = claims.email.split('@')[0] || 'Customer';
        const name = (claims.name && claims.name.trim()) || localPart;
        buyer = await (prisma as any).buyer.create({
          data: {
            name,
            email: claims.email,
            googleSub: claims.sub,
            passwordHash: null,
            phoneVerified: false,
          }
        });
      }

      if (!buyer.isActive) {
        return res.status(403).json({ error: 'Account is disabled.', errorKey: 'err_account_disabled' });
      }

      buyer = await persistGoogleAvatarIfNeeded(buyer, claims.picture);

      if (await maybeBuyerMfaChallenge(buyer, res)) return;
      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.json({
        status: 'ok',
        ...tokens,
        requiresPhoneVerify: !(tokens as any).buyer?.phoneVerified,
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Google login failed.' });
    }
  }

  /** Authenticated: send OTP to prove a (new) phone number. */
  static async sendProfilePhoneOtp(req: StorefrontRequest, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = iraqPhoneNormalize(phoneRaw) || normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
      }
      const taken = await (prisma as any).buyer.findFirst({
        where: { phone, NOT: { id: req.buyer!.id } },
      });
      if (taken) {
        return res.status(409).json({
          error: 'Phone already registered.',
          errorKey: 'err_phone_registered',
        });
      }
      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: 'buyer',
        purpose: 'profile',
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
        ...debugCodeField(started.debugCode),
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: 'Failed to send code.',
        errorKey: err.errorKey || 'err_generic',
      });
    }
  }

  /** Authenticated: confirm OTP and lock phone as verified. */
  static async confirmProfilePhone(req: StorefrontRequest, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = iraqPhoneNormalize(phoneRaw) || normalizeIraqPhone(phoneRaw);
      const code = String(req.body?.code || req.body?.otp || '').trim();
      if (!phone || phone.length < 12) {
        return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
      }
      if (!code) {
        return res.status(400).json({ error: 'Code required', errorKey: 'err_otp_required' });
      }
      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({
          error: 'Invalid or expired code.',
          errorKey: 'err_otp_invalid',
        });
      }
      const taken = await (prisma as any).buyer.findFirst({
        where: { phone, NOT: { id: req.buyer!.id } },
      });
      if (taken) {
        return res.status(409).json({
          error: 'Phone already registered.',
          errorKey: 'err_phone_registered',
        });
      }
      const buyer = await (prisma as any).buyer.update({
        where: { id: req.buyer!.id },
        data: {
          phone,
          phoneVerified: true,
          phoneVerifiedAt: new Date(),
        },
      });
      res.json({ status: 'ok', buyer: publicBuyer(buyer) });
    } catch (err: any) {
      res.status(500).json({
        error: 'Failed to verify phone.',
        errorKey: 'err_generic',
      });
    }
  }

  static async refresh(req: Request, res: Response) {
    try {
      const refreshToken = String(req.body?.refreshToken || '').trim();
      if (!refreshToken) return res.status(400).json({ error: 'refreshToken required.', errorKey: 'err_refresh_required' });

      const tokenHash = crypto.createHash('sha256').update(refreshToken).digest('hex');
      const row = await (prisma as any).buyerRefreshToken.findUnique({
        where: { tokenHash },
        include: { buyer: true }
      });

      if (!row || !row.buyer?.isActive) {
        return res.status(401).json({ error: 'Refresh token invalid or expired.', errorKey: 'err_refresh_invalid' });
      }

      // Reuse of an already-rotated token. Concurrent retries within 60s
      // (two 401s at once) must not wipe the buyer's sessions.
      if (row.consumedAt) {
        const ageMs = Date.now() - new Date(row.consumedAt).getTime();
        if (ageMs < 60_000) {
          const tokens = await issueBuyerTokens(row.buyer);
          if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
          return res.json({ status: 'ok', ...tokens });
        }
        await (prisma as any).buyerRefreshToken.deleteMany({ where: { buyerId: row.buyerId } });
        console.warn('[auth] refresh token reuse. Sessions revoked', row.buyerId);
        return res.status(401).json({ error: 'Refresh token reuse detected.', errorKey: 'err_refresh_reuse' });
      }

      if (row.expiresAt < new Date()) {
        await (prisma as any).buyerRefreshToken.delete({ where: { id: row.id } }).catch(() => {});
        return res.status(401).json({ error: 'Refresh token invalid or expired.', errorKey: 'err_refresh_invalid' });
      }

      await (prisma as any).buyerRefreshToken.update({
        where: { id: row.id },
        data: { consumedAt: new Date() }
      });
      const tokens = await issueBuyerTokens(row.buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) return res.json(tokens);
      res.json({ status: 'ok', ...tokens });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Refresh failed.' });
    }
  }

  static async logout(req: StorefrontRequest, res: Response) {
    try {
      const refreshToken = String(req.body?.refreshToken || '').trim();
      if (refreshToken) {
        const tokenHash = crypto.createHash('sha256').update(refreshToken).digest('hex');
        await (prisma as any).buyerRefreshToken.deleteMany({ where: { tokenHash } });
      } else if (req.buyer?.id) {
        await (prisma as any).buyerRefreshToken.deleteMany({ where: { buyerId: req.buyer.id } });
      }
      res.json({ status: 'ok' });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Logout failed.' });
    }
  }

  static async me(req: StorefrontRequest, res: Response) {
    try {
      const buyer = await (prisma as any).buyer.findUnique({ where: { id: req.buyer!.id } });
      if (!buyer || !buyer.isActive) {
        return res.status(401).json({ error: 'Buyer not found.', errorKey: 'err_buyer_not_found' });
      }
      res.json({ status: 'ok', buyer: publicBuyer(buyer) });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load profile.' });
    }
  }

  static async updateMe(req: StorefrontRequest, res: Response) {
    try {
      const current = await (prisma as any).buyer.findUnique({ where: { id: req.buyer!.id } });
      if (!current || !current.isActive) {
        return res.status(401).json({ error: 'Buyer not found.', errorKey: 'err_buyer_not_found' });
      }

      const name = String(req.body?.name ?? current.name).trim();
      const emailRaw = String(req.body?.email ?? current.email ?? '').trim().toLowerCase();
      const email = emailRaw || null;
      const phoneRaw = String(req.body?.phone ?? '').trim();
      let phone = current.phone as string | null;
      if (phoneRaw) {
        phone = iraqPhoneNormalize(phoneRaw);
        if (!phone || phone.length < 12) {
          return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
        }
      }
      const password = String(req.body?.password || '');
      const currentPassword = String(req.body?.currentPassword || '');

      if (!name || name.length < 2) {
        return res.status(400).json({ error: 'Name is required.', errorKey: 'err_name_required' });
      }
      if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        return res.status(400).json({ error: 'Enter a valid email.', errorKey: 'validation_email' });
      }
      if (password) {
        if (!currentPassword) {
          return res.status(400).json({
            error: 'Current password is required.',
            errorKey: 'profile_current_password'
          });
        }
        if (
          password.length < 8 ||
          !/[A-Za-z]/.test(password) ||
          !/\d/.test(password)
        ) {
          return res.status(400).json({
            error: 'Password must be at least 8 characters and include a letter and a digit.',
            errorKey: 'validation_password_strong'
          });
        }
        const currentHash = (current as any).passwordHash as string | null | undefined;
        const validCurrent = currentHash
          ? await bcrypt.compare(currentPassword, currentHash)
          : false;
        if (!validCurrent) {
          return res.status(401).json({
            error: 'Wrong current password.',
            errorKey: 'err_wrong_password'
          });
        }
      }

      if (email && email !== current.email) {
        const taken = await (prisma as any).buyer.findFirst({
          where: { email, NOT: { id: current.id } }
        });
        if (taken) {
          return res.status(409).json({ error: 'Email already registered.', errorKey: 'err_email_registered' });
        }
      }
      const phoneChanging = !!(phone && phone !== current.phone);
      if (phoneChanging) {
        const taken = await (prisma as any).buyer.findFirst({
          where: { phone, NOT: { id: current.id } }
        });
        if (taken) {
          return res.status(409).json({ error: 'Phone already registered.', errorKey: 'err_phone_registered' });
        }
        // Phone changes require OTP via confirmProfilePhone — never silent swap.
        return res.status(400).json({
          error: 'Verify the new phone with a code before saving.',
          errorKey: 'err_phone_verify_required',
        });
      }

      const data: any = { name, email };
      // Keep existing phone; verification state unchanged here.
      if (password) data.passwordHash = await bcrypt.hash(password, 12);

      const avatarIn = req.body?.avatarUrl;
      if (avatarIn !== undefined) {
        const raw = String(avatarIn || '').trim();
        const orgKey = `buyers`;
        if (!raw) {
          await unlinkPublicUpload(current.avatarUrl, orgKey);
          data.avatarUrl = null;
        } else if (raw.startsWith('data:image/')) {
          const saved = await persistUploadedImage(
            raw,
            'avatars',
            `buyer-${current.id}-${Date.now().toString(36)}`,
            orgKey
          );
          if (!saved) {
            return res.status(400).json({
              error: 'Could not save profile picture.',
              errorKey: 'err_avatar_save'
            });
          }
          if (current.avatarUrl && current.avatarUrl !== saved) {
            await unlinkPublicUpload(current.avatarUrl, orgKey);
          }
          data.avatarUrl = saved;
        } else if (
          raw.startsWith('/uploads/') ||
          raw.startsWith('uploads/') ||
          raw.includes('/uploads/')
        ) {
          const marker = raw.indexOf('/uploads/');
          data.avatarUrl =
            marker >= 0
              ? raw.slice(marker).split('?')[0]
              : raw.startsWith('/')
                ? raw.split('?')[0]
                : `/uploads/${raw.replace(/^\/+/, '')}`;
        }
      }

      const buyer = await (prisma as any).buyer.update({
        where: { id: current.id },
        data
      });
      if (password) {
        await (prisma as any).buyerRefreshToken.deleteMany({ where: { buyerId: current.id } });
      }
      res.json({ status: 'ok', buyer: publicBuyer(buyer), ...(password ? { reauthRequired: true } : {}) });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to update profile.' });
    }
  }

  /** Schedule account closure. Credentials stay until deletionEffectiveAt (30 days). */
  static async deleteMe(req: StorefrontRequest, res: Response) {
    try {
      const confirm = String(req.body?.confirm || '').trim();
      if (confirm !== 'DELETE') {
        return res.status(400).json({
          error: 'Type DELETE to confirm.',
          errorKey: 'settings_delete_type_mismatch',
        });
      }
      const current = await (prisma as any).buyer.findUnique({
        where: { id: req.buyer!.id }
      });
      if (!current || !current.isActive) {
        return res.status(401).json({ error: 'Buyer not found.', errorKey: 'err_buyer_not_found' });
      }
      const openOrders = await (prisma as any).order.count({
        where: {
          buyerId: current.id,
          status: { notIn: ['DELIVERED', 'CANCELLED', 'RETURNED', 'FAILED'] },
        },
      });
      if (openOrders > 0) {
        return res.status(409).json({
          error: 'Finish open orders before closing the account.',
          errorKey: 'err_open_orders',
        });
      }
      const requestedAt = new Date();
      const effectiveAt = new Date(requestedAt.getTime() + 30 * 24 * 60 * 60 * 1000);
      await (prisma as any).buyerRefreshToken.deleteMany({ where: { buyerId: current.id } });
      await (prisma as any).buyer.update({
        where: { id: current.id },
        data: {
          deletionRequestedAt: requestedAt,
          deletionEffectiveAt: effectiveAt,
        },
      });
      res.json({
        status: 'scheduled',
        deletionEffectiveAt: effectiveAt.toISOString(),
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to delete account.' });
    }
  }

  /** Cancel a scheduled deletion and issue a normal session. */
  static async cancelDeletion(req: Request, res: Response) {
    try {
      const resumeToken = String(req.body?.resumeToken || '').trim();
      if (!resumeToken) {
        return res.status(400).json({ error: 'resumeToken required.', errorKey: 'err_generic' });
      }
      let payload: any;
      try {
        payload = jwt.verify(resumeToken, ENV.JWT_SECRET);
      } catch {
        return res.status(401).json({ error: 'Resume token expired.', errorKey: 'err_unauthorized' });
      }
      if (payload?.typ !== 'buyer_deletion_resume' || !payload?.buyerId) {
        return res.status(401).json({ error: 'Resume token invalid.', errorKey: 'err_unauthorized' });
      }
      const buyer = await (prisma as any).buyer.update({
        where: { id: String(payload.buyerId) },
        data: { deletionRequestedAt: null, deletionEffectiveAt: null },
      });
      if (!buyer?.isActive) {
        return res.status(403).json({ error: 'Account is disabled.', errorKey: 'err_account_disabled' });
      }
      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }
      if ('deletionPending' in tokens) {
        return res.status(409).json({ error: 'Deletion is still pending.', errorKey: 'err_generic' });
      }
      res.json({ status: 'ok', ...tokens });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Could not cancel deletion.' });
    }
  }

  static async forgotPassword(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
      }
      const buyer = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] }
      });
      // Always return ok to avoid account enumeration
      if (!buyer) {
        return res.json({ status: 'ok', sent: true });
      }
      const code = createOtpCode();
      await storePhoneOtp(phone, code);
      const send = await sendOtpViaOtpiq(phone, code, {
        preferredProvider: 'sms',
        requesterIp: clientIp(req)
      });
      res.json({
        status: 'ok',
        sent: true,
        mock: send.mock,
        ...debugCodeField(code, Boolean(send.mock) && isDirectLoopback(req))
      });
    } catch (err: any) {
      res.status(500).json({ error: 'Failed to send code.', errorKey: 'err_generic' });
    }
  }

  static async resetPassword(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      const code = String(req.body?.code || '').trim();
      const password = String(req.body?.password || '');
      if (!phone || !code) {
        return res.status(400).json({ error: 'Phone and code are required.', errorKey: 'required' });
      }
      if (
        password.length < 8 ||
        !/[A-Za-z]/.test(password) ||
        !/\d/.test(password)
      ) {
        return res.status(400).json({
          error: 'Password must be at least 8 characters and include a letter and a digit.',
          errorKey: 'validation_password_strong'
        });
      }
      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({ error: 'Invalid or expired code.', errorKey: 'err_otp_invalid' });
      }
      const buyer = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] }
      });
      if (!buyer) {
        return res.status(404).json({ error: 'Account not found.', errorKey: 'err_generic' });
      }
      await (prisma as any).buyer.update({
        where: { id: buyer.id },
        data: { passwordHash: await bcrypt.hash(password, 12) }
      });
      await (prisma as any).buyerRefreshToken.deleteMany({ where: { buyerId: buyer.id } });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: 'Reset failed.', errorKey: 'err_generic' });
    }
  }

  static async getCart(req: StorefrontRequest, res: Response) {
    try {
      const origin = mediaOrigin();
      const items = await (prisma as any).cartItem.findMany({
        where: { buyerId: req.buyer!.id },
        orderBy: { updatedAt: 'desc' }
      });
      const productIds = [...new Set(items.map((i: any) => i.productId))];
      const products = productIds.length
        ? await (prisma as any).product.findMany({
            where: {
              id: { in: productIds },
              isAvailable: true,
              AND: [productLaneAnd(requestDataLane(req as any))]
            },
            include: PRODUCT_VARIANTS_INCLUDE
          })
        : [];
      const rawById = new Map<string, any>(products.map((p: any) => [p.id, p]));

      const sellerIds = Array.from(
        new Set(
          products
            .map((p: any) => String(p.sellerId || '').trim())
            .filter((id: string) => id.length > 0)
        )
      ) as string[];
      const sellerRows = sellerIds.length
        ? await prisma.seller.findMany({ where: { id: { in: sellerIds } }, select: { id: true, name: true } })
        : [];
      const sellerNameById = new Map(sellerRows.map((s) => [s.id, s.name]));

      const cart = items
        .map((i: any) => {
          const raw = rawById.get(i.productId);
          if (!raw) return null;
          const qty = Math.max(0, Number(i.quantity) || 0);
          const variants = Array.isArray(raw.variants) ? raw.variants : [];
          let variant =
            variants.find((v: any) => v.id === i.variantId) ||
            null;
          if (!variant && i.variantId) {
            // Stale cart line after SKU delete
            return null;
          }
          if (!variant) {
            variant = pickVariantForQty(raw, Math.max(1, qty)) || variants[0] || null;
          }
          const resolved = resolveVariantUnitPriceForQty(raw, variant, Math.max(1, qty));
          const product = toPublicProduct(raw, origin, qty, requestLocale(req));
          const attrs = variant?.attributes && typeof variant.attributes === 'object' ? variant.attributes : {};
          const sid = String(raw.sellerId || '');
          const publicVariant = variant ? mapVariantPublic(variant, product.id) : null;
          return {
            id: i.id,
            productId: product.id,
            sellerId: sid || null,
            sellerName: sid ? (sellerNameById.get(sid) || 'Supplier') : null,
            variantId: publicVariant?.id || null,
            variantLabel: variantDisplayLabel(variant, raw),
            variant: publicVariant,
            attributes: attrs,
            quantity: qty,
            unitPrice: resolved.unitPrice,
            tier: resolved.tier,
            priceTiers: product.priceTiers,
            product,
            lineTotal: resolved.unitPrice * qty
          };
        })
        .filter(Boolean);

      const groupsMap = new Map<string, any>();
      for (const line of cart as any[]) {
        const sid = String(line.sellerId || 'unknown');
        if (!groupsMap.has(sid)) {
          groupsMap.set(sid, {
            sellerId: line.sellerId,
            sellerName: line.sellerName || 'Supplier',
            itemIds: [] as string[],
            subtotal: 0
          });
        }
        const g = groupsMap.get(sid);
        g.itemIds.push(line.id);
        g.subtotal += Number(line.lineTotal || 0);
      }

      const subtotal = cart.reduce((s: number, i: any) => s + i.lineTotal, 0);
      const savings = cart.reduce((s: number, i: any) => {
        const retail = Number(i.product?.price || 0);
        return s + Math.max(0, (retail - Number(i.unitPrice || 0)) * Number(i.quantity || 0));
      }, 0);
      const itemCount = cart.reduce((s: number, i: any) => s + Number(i.quantity || 0), 0);

      res.json({
        items: cart,
        sellerGroups: [...groupsMap.values()],
        itemCount,
        subtotal,
        savings,
        currency: 'IQD',
        paymentMethods: ['COD'],
        pricingNote: 'Unit price follows retail → wholesale → divider MOQ tiers'
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load cart.' });
    }
  }

  static async upsertCartItem(req: StorefrontRequest, res: Response) {
    try {
      const productRef = String(req.body?.productId || '').trim();
      // Do not use `n || 1` — quantity 0 means remove the line.
      const rawQty = req.body?.quantity ?? req.body?.qty;
      const parsedQty = Number(rawQty);
      const quantity = Number.isFinite(parsedQty)
        ? Math.max(0, Math.min(999999, Math.floor(parsedQty)))
        : 1;
      let variantRef = String(req.body?.variantId || '').trim();
      if (!productRef) return res.status(400).json({ error: 'productId required.', errorKey: 'err_product_id_required' });

      const sellerId = await resolveStorefrontOrgId();
      const product = await findProductByPublicRef(productRef, {
        where: { isAvailable: true },
        include: PRODUCT_VARIANTS_INCLUDE
      });
      if (!product) return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      const productId = String(product.id);
      void sellerId;
      const variants = Array.isArray(product.variants) ? product.variants : [];
      let variant: any = null;
      if (variantRef) {
        const resolvedVid = await resolveVariantId(variantRef, productId);
        variant =
          variants.find((v: any) => v.id === resolvedVid) ||
          variants.find(
            (v: any) =>
              String(v.id) === variantRef ||
              String(v.sku || '').toUpperCase() === variantRef.toUpperCase() ||
              canonicalizeProductSku(v.sku) === canonicalizeProductSku(variantRef)
          ) ||
          null;
      }
      if (!variant) {
        variant = pickVariantForQty(product, Math.max(1, quantity || 1)) || variants[0] || null;
      }
      if (!variant?.id) {
        return res.status(400).json({ error: 'No sellable SKU for this product.', errorKey: 'err_variant_required' });
      }
      const variantId = String(variant.id);

      if (quantity > 0) {
        if (variant.isAvailable === false || product?.isAvailable === false) {
          return res.status(400).json({
            error: 'Some items are out of stock.',
            errorKey: 'err_out_of_stock'
          });
        }
        if (productTracksInventory(product)) {
          const available =
            Math.max(0, (Number(variant.stock || 0) || 0) - (Number(variant.stockReserved || 0) || 0));
          if (available <= 0) {
            return res.status(400).json({
              error: 'Some items are out of stock.',
              errorKey: 'err_out_of_stock'
            });
          }
        }
      }

      if (quantity === 0) {
        await (prisma as any).cartItem.deleteMany({
          where: { buyerId: req.buyer!.id, productId, variantId }
        });
      } else {
        await (prisma as any).cartItem.upsert({
          where: {
            buyerId_productId_variantId: {
              buyerId: req.buyer!.id,
              productId,
              variantId
            }
          },
          create: { buyerId: req.buyer!.id, productId, variantId, quantity },
          update: { quantity }
        });
      }

      return StorefrontController.getCart(req, res);
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to update cart.' });
    }
  }

  static async getWishlist(req: StorefrontRequest, res: Response) {
    try {
      const origin = mediaOrigin();
      const items = await (prisma as any).wishlistItem.findMany({
        where: { buyerId: req.buyer!.id },
        orderBy: { createdAt: 'desc' }
      });
      const productIds = items.map((i: any) => i.productId);
      const products = productIds.length
        ? await (prisma as any).product.findMany({
            where: {
              id: { in: productIds },
              isAvailable: true,
              AND: [productLaneAnd(requestDataLane(req as any))]
            },
            include: PRODUCT_VARIANTS_INCLUDE
          })
        : [];
      const byId = new Map<string, any>(
        products.map((p: any) => {
          const pub = toPublicProduct(p, origin, undefined, requestLocale(req));
          return [p.id, pub];
        })
      );
      res.json({
        items: items
          .map((i: any) => {
            const product = byId.get(i.productId);
            return product ? { id: i.id, productId: product.id, product } : null;
          })
          .filter(Boolean)
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load wishlist.' });
    }
  }

  static async toggleWishlist(req: StorefrontRequest, res: Response) {
    try {
      const productRef = String(req.body?.productId || '').trim();
      if (!productRef) return res.status(400).json({ error: 'productId required.', errorKey: 'err_product_id_required' });

      const product = await findProductByPublicRef(productRef, {
        where: { isAvailable: true, AND: [productLaneAnd(requestDataLane(req as any))] }
      });
      if (!product) return res.status(404).json({ error: 'Product not found.', errorKey: 'err_product_not_found' });
      const productId = String(product.id);

      const existing = await (prisma as any).wishlistItem.findUnique({
        where: {
          buyerId_productId: { buyerId: req.buyer!.id, productId }
        }
      });

      if (existing) {
        await (prisma as any).wishlistItem.delete({ where: { id: existing.id } });
        return res.json({ status: 'ok', wished: false });
      }

      await (prisma as any).wishlistItem.create({
        data: { buyerId: req.buyer!.id, productId }
      });
      return res.json({ status: 'ok', wished: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to update wishlist.' });
    }
  }

  static async checkout(req: StorefrontRequest, res: Response) {
    let reservedLines: { productId: string; quantity: number; variantId?: string | null }[] = [];
    let claimedCart: ClaimedCartItem[] = [];
    let checkoutPlaced = false;
    try {
      const sellerId = await resolveStorefrontOrgId();
      if (!sellerId) {
        return res.status(503).json({ error: 'Storefront organization is not configured.', errorKey: 'err_storefront_org' });
      }

      const customerName = String(req.body?.customerName || req.buyer?.name || '').trim();
      const phone = iraqPhoneNormalize(String(req.body?.phone || req.buyer?.phone || '')) || '';
      const governorate = String(req.body?.governorate || '').trim();
      const district = String(req.body?.district || '').trim();
      const landmark = String(req.body?.landmark || '').trim();
      const rawPay = String(req.body?.paymentMethod || '').trim().toUpperCase();
      const paymentMethod = rawPay === 'WALLET' ? 'WALLET' : normalizePaymentMethod(req.body?.paymentMethod);
      const parsedCoords = parseOptionalCoords(req.body);
      if (!parsedCoords.ok) {
        return res.status(400).json({ error: parsedCoords.error, errorKey: 'err_invalid_coords' });
      }
      const { latitude, longitude } = parsedCoords.coords;

      if (!customerName || !phone || !governorate || !district || !landmark) {
        return res.status(400).json({
          error: 'customerName, phone, governorate, district, and landmark are required.', errorKey: 'err_checkout_fields_required'
        });
      }

      claimedCart = await claimBuyerCart(req.buyer!.id);
      const cartItems = claimedCart;
      if (!cartItems.length) {
        return res.status(400).json({ error: 'Cart is empty.', errorKey: 'err_cart_empty' });
      }

      const availableRows = await (prisma as any).product.findMany({
        where: {
          id: { in: cartItems.map((i: any) => i.productId) },
          isAvailable: true,
          AND: [productLaneAnd(requestDataLane(req as any))]
        },
        select: { id: true }
      });
      const availableIds = new Set<string>(availableRows.map((p: any) => p.id));
      const staleCartIds = cartItems
        .filter((i: any) => !availableIds.has(i.productId))
        .map((i: any) => i.id);
      if (staleCartIds.length) {
        await (prisma as any).cartItem.deleteMany({ where: { id: { in: staleCartIds } } });
      }
      const activeCartItems = cartItems.filter((i: any) => availableIds.has(i.productId));
      if (!activeCartItems.length) {
        return res.status(400).json({ error: 'Cart is empty.', errorKey: 'err_cart_empty' });
      }

      const products = await (prisma as any).product.findMany({
        include: PRODUCT_VARIANTS_INCLUDE,
        where: {
          id: { in: activeCartItems.map((i: any) => i.productId) },
          isAvailable: true,
          AND: [productLaneAnd(requestDataLane(req as any))]
        }
      });
      const byId = new Map<string, any>(products.map((p: any) => [p.id, p]));

      // Build priced lines tagged with product.sellerId
      type PricedLine = {
        sellerId: string;
        productId: string;
        variantId: string;
        sku: string | null;
        name: string;
        attributes: any;
        quantity: number;
        unitPrice: number;
        tier: any;
        lineTotal: number;
        isDropship: boolean;
      };
      const pricedLines: PricedLine[] = [];
      for (const item of activeCartItems) {
        const p = byId.get(item.productId);
        if (!p) {
          return res.status(400).json({
            error: 'A cart product is no longer available.',
            errorKey: 'err_cart_product_missing'
          });
        }
        const ownerId = String(p.sellerId || sellerId);
        const qty = Math.max(1, Number(item.quantity) || 1);
        const variants = Array.isArray(p.variants) ? p.variants : [];
        let variant =
          (item.variantId && variants.find((v: any) => v.id === item.variantId)) || null;
        if (!variant) {
          variant = pickVariantForQty(p, qty) || variants[0] || null;
        }
        if (!variant) {
          return res.status(400).json({
            error: `No sellable SKU for ${p.nameCkb || p.nameEn}.`,
            errorKey: 'err_variant_required'
          });
        }

        const isDropship =
          String(p.fulfillmentMode || '').toUpperCase() === 'DROPSHIP';
        if (variant.isAvailable === false || p.isAvailable === false) {
          return res.status(400).json({
            error: `Insufficient stock for ${p.nameCkb || p.nameEn}.`,
            errorKey: 'err_insufficient_stock'
          });
        }

        const ownerSettings = await loadWalletSettingsMap(ownerId);
        if (String(ownerSettings.get('sysStorePaused') || '').toLowerCase() === 'true') {
          const nm = (await prisma.seller.findUnique({ where: { id: ownerId }, select: { name: true } }))?.name || 'Supplier';
          return res.status(503).json({
            error: `${nm} is paused. Remove their items to checkout.`,
            errorKey: 'err_store_paused',
            storePaused: true,
            sellerId: ownerId
          });
        }

        const resolved = resolveVariantUnitPriceForQty(p, variant, qty);
        const unit = toIntegerIqd(resolved.unitPrice);
        const lineTotal = unit * qty;
        const label = variantDisplayLabel(variant, p);
        const attrs =
          variant.attributes && typeof variant.attributes === 'object' ? variant.attributes : {};
        pricedLines.push({
          sellerId: ownerId,
          productId: p.id,
          variantId: variant.id,
          sku: variant.sku || null,
          name: label
            ? `${p.nameCkb || p.nameEn} — ${label}`
            : p.nameCkb || p.nameEn,
          attributes: attrs,
          quantity: qty,
          unitPrice: unit,
          tier: resolved.tier,
          lineTotal,
          isDropship
        });
      }

      if (!pricedLines.length) {
        return res.status(400).json({ error: 'Unable to price cart items.', errorKey: 'err_unable_price_cart' });
      }

      const bySeller = new Map<string, PricedLine[]>();
      for (const l of pricedLines) {
        if (!bySeller.has(l.sellerId)) bySeller.set(l.sellerId, []);
        bySeller.get(l.sellerId)!.push(l);
      }
      const sellerIdsInCart = [...bySeller.keys()];

      if (requiresSingleSellerCheckout(paymentMethod) && sellerIdsInCart.length > 1) {
        return res.status(400).json({
          error: 'Mixed-supplier carts require Cash on Delivery. Or checkout one supplier at a time for wallet pay.',
          errorKey: 'err_checkout_multi_use_cod'
        });
      }

      // Coupons only when single-seller cart (coupon is seller-scoped).
      const couponCode = String(req.body?.couponCode || '').trim();
      if (couponCode && sellerIdsInCart.length > 1) {
        return res.status(400).json({
          error: 'Coupons apply to single-supplier carts only.',
          errorKey: 'err_coupon_single_seller'
        });
      }

      const createdOrders: any[] = [];
      const allReserved: { productId: string; quantity: number; variantId?: string | null }[] = [];

      const compensate = async () => {
        for (const o of createdOrders) {
          try {
            await (prisma as any).order.update({
              where: { id: o.id },
              data: { status: 'CANCELLED', paymentStatus: 'FAILED' }
            });
          } catch { /* best effort */ }
        }
        if (allReserved.length) {
          try { await releaseStock(allReserved); } catch { /* ignore */ }
        }
      };

      try {
        for (const sid of sellerIdsInCart) {
          const lines = bySeller.get(sid)!;
          let totalIqd = toIntegerIqd(lines.reduce((s, l) => s + l.lineTotal, 0));
          const parcels = lines.reduce((s, l) => s + l.quantity, 0);
          const subtotalIqd = totalIqd;
          let discountIqd = 0;
          let couponQuote: any = null;
          if (couponCode && sellerIdsInCart.length === 1) {
            const quoted = await quoteCoupon({
              sellerId: sid,
              code: couponCode,
              subtotalIqd
            });
            if (!quoted.ok) {
              await compensate();
              return res.status(400).json({ error: quoted.error, errorKey: quoted.errorKey });
            }
            couponQuote = quoted.quote;
            discountIqd = quoted.quote.discountIqd;
            totalIqd = quoted.quote.totalIqd;
          }

          const sellerSettings = await loadWalletSettingsMap(sid);
          if (isOnlineMethod(paymentMethod) && !credentialsFor(paymentMethod, sellerSettings)) {
            await compensate();
            return res.status(400).json({
              error: `${paymentMethod} is not available for this supplier. Choose COD.`,
              errorKey: 'err_payment_unavailable'
            });
          }

          const groupReserved = lines
            .filter((l) => !l.isDropship)
            .map((l) => ({
              productId: l.productId,
              quantity: l.quantity,
              variantId: l.variantId
            }));
          if (
            (isOnlineMethod(paymentMethod) || paymentMethod === 'WALLET' || paymentMethod === 'COD') &&
            groupReserved.length
          ) {
            await reserveStock(groupReserved);
            allReserved.push(...groupReserved);
          }

          const reservedUntil = isOnlineMethod(paymentMethod)
            ? new Date(Date.now() + 15 * 60 * 1000)
            : null;

          const { resolveShippingFee } = await import('../services/promotions.js');
          const ship = await resolveShippingFee({
            sellerId: sid,
            governorate,
            cartTotalIqd: totalIqd,
            buyerId: req.buyer!.id
          });
          const shippingIqd = toIntegerIqd(ship.feeIqd);
          const payableIqd = toIntegerIqd(totalIqd + shippingIqd);

          let order = await (prisma as any).order.create({
            data: {
              status: isOnlineMethod(paymentMethod) || paymentMethod === 'WALLET' ? 'AWAITING_PAYMENT' : 'PENDING',
              customerName,
              phone,
              governorate,
              district,
              landmark,
              latitude,
              longitude,
              parcelsCount: parcels || 1,
              totalUsd: payableIqd,
              exchangeRate: 1,
              codAmountIqd: payableIqd,
              vip: Boolean(req.body?.vip),
              sellerId: sid,
              buyerId: req.buyer!.id,
              paymentMethod,
              paymentStatus: isOnlineMethod(paymentMethod) || paymentMethod === 'WALLET' ? 'PENDING' : 'NOT_REQUIRED',
              reservedUntil,
              paymentMeta: seedTimeline(
                {
                  lines,
                  subtotalIqd,
                  discountIqd,
                  shippingIqd,
                  freeShippingApplied: ship.freeShippingApplied,
                  plusWaived: ship.plusWaived,
                  freeShippingThresholdIqd: ship.freeShippingThresholdIqd,
                  coupon: couponQuote
                    ? {
                        id: couponQuote.couponId,
                        code: couponQuote.code,
                        type: couponQuote.type,
                        value: couponQuote.value,
                        discountIqd
                      }
                    : null,
                  codStockHeld: paymentMethod === 'COD' && groupReserved.length > 0
                },
                isOnlineMethod(paymentMethod) ? 'AWAITING_PAYMENT' : 'PENDING'
              ),
              lines: {
                create: lines.map((l: any) => ({
                  productId: l.productId,
                  variantId: l.variantId ? String(l.variantId) : null,
                  sku: l.sku ? String(l.sku) : null,
                  name: String(l.name || ''),
                  quantity: Math.max(1, Number(l.quantity) || 1),
                  unitPrice: toIntegerIqd(l.unitPrice),
                  lineTotal: toIntegerIqd(l.lineTotal),
                  tier: l.tier != null ? String(l.tier) : null
                }))
              }
            }
          });

          let paymentPayload: any = null;
          if (paymentMethod === 'WALLET') {
            const { settleWalletCheckout } = await import('../services/laniBank.js');
            const charged = await runWalletCharge({
              couponId: couponQuote?.couponId,
              claimCoupon: (id) => incrementCouponUse(id),
              releaseCoupon: (id) => releaseCouponUse(id),
              settle: () =>
                settleWalletCheckout({
                  buyerId: req.buyer!.id,
                  sellerId: sid,
                  orderId: order.id,
                  amountIqd: payableIqd,
                  lines: groupReserved
                })
            });
            if (!charged.ok) {
              await compensate();
              try {
                await (prisma as any).order.delete({ where: { id: order.id } });
              } catch { /* best effort */ }
              const exhausted = charged.errorKey === 'err_coupon_exhausted';
              return res.status(400).json({
                error: exhausted
                  ? 'Coupon usage limit reached.'
                  : 'Wallet balance is not enough for this order.',
                errorKey: charged.errorKey
              });
            }
            order = await (prisma as any).order.findUnique({ where: { id: order.id } });
          } else if (isOnlineMethod(paymentMethod)) {
            const creds = credentialsFor(paymentMethod, sellerSettings)!;
            const qiInAppCard = resolveQiInAppCard(paymentMethod, req.body);
            try {
              if (qiInAppCard) {
                // Defer Qi create until the buyer submits card fields in-app.
                order = await (prisma as any).order.update({
                  where: { id: order.id },
                  data: {
                    reservedUntil,
                    paymentMeta: {
                      ...(order.paymentMeta as any),
                      lines,
                      provider: paymentMethod,
                      mode: 'IN_APP_CARD',
                      qrCode: null,
                      payUrl: null,
                      readableCode: null,
                      personalAppLink: null,
                      validUntil: reservedUntil?.toISOString() || null,
                      providerPaymentId: null,
                      requestId: null,
                      appChannel: false
                    }
                  }
                });
                paymentPayload = {
                  provider: paymentMethod,
                  mode: 'IN_APP_CARD',
                  paymentId: null,
                  requestId: null,
                  qrCode: null,
                  payUrl: null,
                  readableCode: null,
                  personalAppLink: null,
                  validUntil: reservedUntil?.toISOString() || null,
                  appChannel: false
                };
              } else {
              const provider = getProvider(paymentMethod);
              const appChannel = resolvePaymentAppChannel(paymentMethod, req.body);
              const created = await provider.createPayment({
                orderId: order.id,
                amountIqd: payableIqd,
                description: `Lani #${order.id.slice(0, 8)}`,
                callbackUrl: paymentCallbackUrl(paymentMethod),
                credentials: creds,
                appChannel,
              });
              const hasPaySurface = Boolean(
                created.payUrl ||
                  created.personalAppLink ||
                  created.qrCode ||
                  created.readableCode ||
                  // Native Qi SDK only needs paymentId (+ requestId).
                  (appChannel && created.externalPaymentId)
              );
              if (!hasPaySurface) {
                throw new Error(
                  `${paymentMethod} did not return a payment link or QR code. Check merchant sandbox credentials.`
                );
              }
              const externalId =
                paymentMethod === 'FASTPAY' || paymentMethod === 'ASIAPAY'
                  ? order.id
                  : created.externalPaymentId;
              order = await (prisma as any).order.update({
                where: { id: order.id },
                data: {
                  externalPaymentId: externalId,
                  reservedUntil: created.validUntil
                    ? new Date(created.validUntil)
                    : reservedUntil,
                  paymentMeta: {
                    ...(order.paymentMeta as any),
                    lines,
                    provider: paymentMethod,
                    qrCode: created.qrCode || null,
                    payUrl: created.payUrl || null,
                    readableCode: created.readableCode || null,
                    personalAppLink: created.personalAppLink || null,
                    validUntil: created.validUntil || null,
                    providerPaymentId: created.externalPaymentId,
                    requestId: created.requestId || null,
                    appChannel: appChannel === true
                  }
                }
              });
              paymentPayload = {
                provider: paymentMethod,
                paymentId: externalId,
                requestId: created.requestId || null,
                qrCode: created.qrCode || null,
                payUrl: created.payUrl || created.personalAppLink || null,
                readableCode: created.readableCode || null,
                personalAppLink: created.personalAppLink || null,
                validUntil: created.validUntil || order.reservedUntil,
                appChannel: appChannel === true
              };
              }
            } catch (payErr: any) {
              await compensate();
              await (prisma as any).order.update({
                where: { id: order.id },
                data: {
                  paymentStatus: 'FAILED',
                  status: 'FAILED',
                  paymentMeta: {
                    lines,
                    error: String(payErr?.message || 'Payment initiation failed')
                  }
                }
              }).catch(() => null);
              return res.status(502).json({
                error: payErr?.message || 'Payment provider failed to start checkout.'
              });
            }
          }

          if (couponQuote?.couponId && paymentMethod !== 'WALLET' && !isOnlineMethod(paymentMethod)) {
            const burned = await incrementCouponUse(couponQuote.couponId);
            if (!burned.ok) {
              await compensate();
              try {
                await (prisma as any).order.delete({ where: { id: order.id } });
              } catch { /* best effort */ }
              return res.status(400).json({
                error: 'Coupon usage limit reached.',
                errorKey: 'err_coupon_exhausted'
              });
            }
          }

          if (!isOnlineMethod(paymentMethod)) {
            try {
              const { enqueueDropshipJobsForOrder } = await import(
                '../services/dropship/fulfillment.js'
              );
              void enqueueDropshipJobsForOrder(order.id);
            } catch {
              /* dropship optional */
            }
          }

          try {
            const { publishLive } = await import('../services/liveBus.js');
            publishLive({
              type: 'orders',
              sellerId: sid,
              payload: { action: 'create', id: order.id, source: 'storefront' }
            });
            const { notifySellerStaff } = await import('../services/sellerPush.js');
            void notifySellerStaff({
              sellerId: sid,
              type: 'order_new',
              payload: { orderId: order.id, action: 'create' }
            });
            const { notifyPlatformOperators } = await import('../services/adminPush.js');
            void notifyPlatformOperators({
              type: 'order_new',
              route: '/orders',
              sellerId: sid,
              payload: { orderId: String(order.id) }
            });
          } catch { /* live bus optional */ }

          createdOrders.push({
            id: order.id,
            status: order.status,
            sellerId: sid,
            customerName: order.customerName,
            phone: order.phone,
            governorate: order.governorate,
            district: order.district,
            landmark: order.landmark,
            ...coordsPayload(order),
            parcelsCount: order.parcelsCount,
            total: toIntegerIqd(order.codAmountIqd ?? order.totalUsd),
            subtotalIqd,
            discountIqd,
            shippingIqd,
            freeShippingApplied: ship.freeShippingApplied,
            plusWaived: ship.plusWaived,
            freeShippingThresholdIqd: ship.freeShippingThresholdIqd,
            coupon: couponQuote
              ? { code: couponQuote.code, discountIqd: couponQuote.discountIqd }
              : null,
            codAmountIqd: toIntegerIqd(order.codAmountIqd),
            currency: 'IQD',
            paymentMethod: order.paymentMethod,
            paymentStatus: order.paymentStatus,
            vip: Boolean(order.vip),
            lines,
            payment: paymentPayload,
            createdAt: order.createdAt
          });
        }

        // Cart rows were claimed at the start of checkout so a second submit
        // cannot place the same lines again.
        checkoutPlaced = true;
        reservedLines = allReserved;
        const primary = createdOrders[0];
        res.status(201).json({
          status: 'ok',
          paymentMethod,
          payment: primary?.payment || null,
          checkoutSplitCount: createdOrders.length,
          orders: createdOrders,
          order: primary
        });
      } catch (inner: any) {
        await compensate();
        throw inner;
      }
    } catch (err: any) {
      if (reservedLines.length) {
        try {
          await releaseStock(reservedLines);
        } catch {
          /* ignore */
        }
      }
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Checkout failed.' });
    } finally {
      if (!checkoutPlaced && claimedCart.length) {
        try {
          await restoreBuyerCart(claimedCart);
        } catch {
          /* buyer can add the items again */
        }
      }
    }
  }

  static async paymentMethods(req: StorefrontRequest, res: Response) {
    try {
      const lang = requestLocale(req);
      const qSeller = String(req.query?.sellerId || '').trim();
      const storefrontId = await resolveStorefrontOrgId();
      const sellerId = qSeller || storefrontId || '';

      // Always resolve methods (platform env wallets like ZainCash UAT work
      // even when storefront org is unset — never COD-only for that reason).
      const methods = await listPublicPaymentMethods(
        sellerId || 'platform',
        lang
      );

      // Wallets first, COD last — so ZainCash is visible without scrolling.
      methods.sort((a, b) => {
        if (a.id === 'COD' && b.id !== 'COD') return 1;
        if (a.id !== 'COD' && b.id === 'COD') return -1;
        return 0;
      });

      res.json({ methods, currency: 'IQD' });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list payment methods.' });
    }
  }

  /**
   * Credentials the official Qi Mobile SDK needs to open native card UI.
   * Safe for the buyer app — Qi’s own SDK embeds these on-device.
   */
  static async qiMobileConfig(_req: StorefrontRequest, res: Response) {
    try {
      const { ENV } = await import('../config/env.js');
      const { OFFICIAL_SANDBOX } = await import('../services/payments/sandboxDefaults.js');
      const qiEnv = String(ENV.QI_ENV || '').trim().toLowerCase();
      const sandbox = qiEnv === 'sandbox' || qiEnv === '';
      const baseRaw = String(ENV.QI_API_BASE || '').trim() ||
        (sandbox ? OFFICIAL_SANDBOX.QI.apiBase : '');
      // SDK base is host without trailing /api/v1 — Android wants trailing /.
      let baseUrl = baseRaw.replace(/\/api\/v1\/?$/, '').replace(/\/$/, '');
      if (!baseUrl) baseUrl = 'https://uat-sandbox-3ds-api.qi.iq';
      const terminalId = String(ENV.QI_MERCHANT_ID || '').trim() ||
        (sandbox ? OFFICIAL_SANDBOX.QI.merchantId : '');
      const authUsername = String(ENV.QI_USERNAME || '').trim() ||
        (sandbox ? OFFICIAL_SANDBOX.QI.username : terminalId);
      const authPassword = String(ENV.QI_SECRET || '').trim() ||
        (sandbox ? OFFICIAL_SANDBOX.QI.secret : '');
      const publicKey = String(ENV.QI_PUBLIC_KEY || '').trim();
      if (!terminalId || !authPassword) {
        return res.status(503).json({
          error: 'Qi mobile SDK is not configured.',
          errorKey: 'err_qi_mobile_config'
        });
      }
      res.json({
        provider: 'QI',
        baseUrl,
        terminalId,
        authUsername,
        authPassword,
        publicKey,
        nativeReady: Boolean(publicKey),
        sandbox
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load Qi config.' });
    }
  }

  /**
   * Native in-app SuperQi charge: buyer enters card in Flutter; we forward to Qi
   * create-payment with paymentData and never persist PAN/CVV.
   */
  static async qiCharge(req: StorefrontRequest, res: Response) {
    try {
      const orderId = String(req.params.id || '').trim();
      const order = await findBuyerOrder(req, orderId);
      if (!order) {
        return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      }
      if (String(order.paymentMethod || '').toUpperCase() !== 'QI') {
        return res.status(400).json({
          error: 'Order is not a SuperQi payment.',
          errorKey: 'err_payment_method'
        });
      }
      if (String(order.paymentStatus || '').toUpperCase() === 'PAID') {
        return res.json({
          orderId,
          paymentStatus: 'PAID',
          status: order.status,
          already: true
        });
      }
      if (String(order.paymentStatus || '').toUpperCase() !== 'PENDING') {
        return res.status(409).json({
          error: 'Order is not awaiting payment.',
          errorKey: 'err_payment_not_pending'
        });
      }

      const card = parseQiCardBody(req.body);
      if (!card.ok) {
        return res.status(400).json({ error: card.error, errorKey: card.errorKey });
      }

      const amountIqd = toIntegerIqd(order.codAmountIqd ?? order.totalUsd);
      const sellerId = String(order.sellerId || '').trim();
      const sellerSettings = await loadWalletSettingsMap(sellerId || 'platform');
      const creds = credentialsFor('QI', sellerSettings);
      if (!creds) {
        return res.status(400).json({
          error: 'SuperQi is not available for this supplier.',
          errorKey: 'err_payment_unavailable'
        });
      }

      if (providerDemoEnabled('QI')) {
        const paid = await markOrderPaid(order.id, amountIqd);
        if (!paid.ok && !('already' in paid && paid.already)) {
          return res.status(502).json({
            error: 'Could not mark demo payment paid.',
            errorKey: 'err_qi_charge_failed'
          });
        }
        const refreshed = await (prisma as any).order.findUnique({ where: { id: order.id } });
        return res.json({
          orderId,
          paymentStatus: refreshed?.paymentStatus || 'PAID',
          status: refreshed?.status,
          demo: true
        });
      }

      const provider = getProvider('QI');
      const created = await provider.createPayment({
        orderId: order.id,
        amountIqd,
        description: `Lani #${order.id.slice(0, 8)}`,
        callbackUrl: paymentCallbackUrl('QI'),
        credentials: creds,
        appChannel: false,
        paymentData: card.data,
        browserInfo: undefined
      });

      const qiStatus = String((created.raw as any)?.status || '').toUpperCase();
      const metaPrev = (order.paymentMeta as any) || {};
      await (prisma as any).order.update({
        where: { id: order.id },
        data: {
          externalPaymentId: created.externalPaymentId,
          reservedUntil: created.validUntil
            ? new Date(created.validUntil)
            : order.reservedUntil,
          paymentMeta: {
            ...metaPrev,
            mode: 'IN_APP_CARD',
            provider: 'QI',
            providerPaymentId: created.externalPaymentId,
            requestId: created.requestId || null,
            validUntil: created.validUntil || null,
            payUrl: null,
            personalAppLink: null,
            qiStatus,
            maskedPan: (created.raw as any)?.maskedPan || null
          }
        }
      });

      if (qiStatus === 'SUCCESS' || qiStatus === 'PAID' || qiStatus === 'COMPLETED') {
        const paid = await markOrderPaid(order.id, amountIqd);
        if (!paid.ok && !(paid as any).already) {
          return res.status(502).json({
            error: 'Payment succeeded at SuperQi but order update failed. Contact support.',
            errorKey: 'err_qi_mark_paid'
          });
        }
        const refreshed = await (prisma as any).order.findUnique({ where: { id: order.id } });
        return res.json({
          orderId,
          paymentStatus: refreshed?.paymentStatus || 'PAID',
          status: refreshed?.status,
          paymentId: created.externalPaymentId,
          maskedPan: (created.raw as any)?.maskedPan || null
        });
      }

      if (
        qiStatus === 'FAILED' ||
        qiStatus === 'DECLINED' ||
        qiStatus === 'CANCELLED' ||
        qiStatus === 'AUTHENTICATION_FAILED'
      ) {
        return res.status(402).json({
          error: 'Card was declined. Check details or try another card.',
          errorKey: 'err_qi_card_declined',
          paymentStatus: 'PENDING',
          qiStatus
        });
      }

      // AUTHENTICATION_REQUIRED / CREATED — rare with withoutAuthenticate sandbox.
      return res.status(202).json({
        error: 'Additional authentication is required. Try again or pick another method.',
        errorKey: 'err_qi_auth_required',
        paymentStatus: 'PENDING',
        qiStatus,
        paymentId: created.externalPaymentId
      });
    } catch (err: any) {
      const key = String(err?.errorKey || 'err_qi_charge_failed').trim();
      const msg = String(err?.message || 'SuperQi charge failed.');
      const safe = msg.replace(/\d{12,19}/g, '[pan]').slice(0, 240);
      return res.status(key === 'err_qi_card_number' ||
        key === 'err_qi_card_cvc' ||
        key === 'err_qi_card_expiry' ||
        key === 'err_qi_card_holder' ||
        key === 'err_qi_card_declined'
        ? 400
        : 502).json({
        error: safe,
        errorKey: key || 'err_qi_charge_failed'
      });
    }
  }

  /** Preview coupon discount against the buyer's current cart. */
  static async previewCoupon(req: StorefrontRequest, res: Response) {
    try {
      const cartItems = await (prisma as any).cartItem.findMany({
        where: { buyerId: req.buyer!.id }
      });
      if (!cartItems.length) {
        return res.status(400).json({ error: 'Cart is empty.', errorKey: 'err_cart_empty' });
      }
      const products = await (prisma as any).product.findMany({
        include: PRODUCT_VARIANTS_INCLUDE,
        where: {
          id: { in: cartItems.map((i: any) => i.productId) },
          isAvailable: true,
          AND: [productLaneAnd(requestDataLane(req as any))]
        }
      });
      const byId = new Map<string, any>(products.map((p: any) => [p.id, p]));
      const sellerIds = new Set<string>();
      let subtotalIqd = 0;
      for (const item of cartItems) {
        const p = byId.get(item.productId);
        if (!p) continue;
        const sid = String(p.sellerId || '').trim();
        if (sid) sellerIds.add(sid);
        const qty = Math.max(1, Number(item.quantity) || 1);
        const resolved = resolveProductUnitPriceForQty(p, qty);
        subtotalIqd += toIntegerIqd(resolved.unitPrice) * qty;
      }
      if (sellerIds.size > 1) {
        return res.status(400).json({
          error: 'Coupons apply to single-supplier carts only.',
          errorKey: 'err_coupon_single_seller'
        });
      }
      const sellerId =
        [...sellerIds][0] || (await resolveStorefrontOrgId()) || '';
      if (!sellerId) {
        return res.status(503).json({
          error: 'Storefront organization is not configured.',
          errorKey: 'err_storefront_org'
        });
      }
      subtotalIqd = toIntegerIqd(subtotalIqd);
      const quoted = await quoteCoupon({
        sellerId,
        code: String(req.body?.code || ''),
        subtotalIqd
      });
      if (!quoted.ok) {
        return res.status(400).json({ error: quoted.error, errorKey: quoted.errorKey });
      }
      res.json({ ok: true, ...quoted.quote });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to preview coupon.' });
    }
  }

  static async paymentStatus(req: StorefrontRequest, res: Response) {
    try {
      const orderId = String(req.params.id || '').trim();
      const order = await (prisma as any).order.findUnique({ where: { id: orderId } });
      if (!order) return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      if (order.buyerId && order.buyerId !== req.buyer!.id) {
        return res.status(403).json({ error: 'Forbidden.', errorKey: 'err_forbidden' });
      }
      // Also allow phone match for older orders without buyerId
      if (!order.buyerId && req.buyer?.phone) {
        const p = iraqPhoneNormalize(req.buyer.phone);
        if (p && order.phone !== p && order.phone !== req.buyer.phone) {
          return res.status(403).json({ error: 'Forbidden.', errorKey: 'err_forbidden' });
        }
      }

      if (order.paymentStatus === 'PENDING' && isOnlineMethod(order.paymentMethod)) {
        try {
          await PaymentWebhookController.confirmOrderPayment(order, {
            persistFailure: false
          });
        } catch (err: any) {
          // Never fail the poll endpoint — buyers still need PENDING while
          // typing a Qi card or when the PSP is briefly unreachable.
          console.warn(
            '[payment-status] confirm skipped:',
            err?.message || err
          );
        }
        const refreshed = await (prisma as any).order.findUnique({ where: { id: orderId } });
        if (!refreshed) {
          return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
        }
        return res.json({
          orderId,
          paymentMethod: refreshed.paymentMethod,
          paymentStatus: refreshed.paymentStatus,
          status: refreshed.status,
          total: toIntegerIqd(refreshed.codAmountIqd),
          currency: 'IQD',
          payment: publicPaymentFromMeta(refreshed)
        });
      }

      res.json({
        orderId,
        paymentMethod: order.paymentMethod,
        paymentStatus: order.paymentStatus,
        status: order.status,
        total: toIntegerIqd(order.codAmountIqd),
        currency: 'IQD',
        payment: publicPaymentFromMeta(order)
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to check payment status.' });
    }
  }

  /** Buyer order history — matched by buyerId or normalized phone. */
  static async listOrders(req: StorefrontRequest, res: Response) {
    try {
      const buyer = await (prisma as any).buyer.findUnique({
        where: { id: req.buyer!.id }
      });
      const phone = buyer?.phone ? iraqPhoneNormalize(buyer.phone) || buyer.phone : null;
      const orders = await (prisma as any).order.findMany({
        where: {
          OR: [
            { buyerId: req.buyer!.id },
            ...(phone ? [{ phone }, { phone: buyer.phone }] : [])
          ]
        },
        orderBy: { createdAt: 'desc' },
        take: 50
      });
      res.json({
        items: orders.map((o: any) => ({
          id: o.id,
          status: o.status,
          sellerId: o.sellerId || null,
          customerName: o.customerName,
          phone: o.phone,
          governorate: o.governorate,
          district: o.district,
          landmark: o.landmark,
          ...coordsPayload(o),
          parcelsCount: o.parcelsCount,
          total: toIntegerIqd(o.codAmountIqd ?? o.totalUsd),
          codAmountIqd: toIntegerIqd(o.codAmountIqd),
          currency: 'IQD',
          paymentMethod: o.paymentMethod || 'COD',
          paymentStatus: o.paymentStatus || 'NOT_REQUIRED',
          vip: Boolean(o.vip),
          items: orderLinesFromMeta(o.paymentMeta),
          payment: publicPaymentFromMeta(o),
          tracking: publicTracking(o),
          createdAt: o.createdAt
        })),
        total: orders.length
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list orders.' });
    }
  }

  static async getOrder(req: StorefrontRequest, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const order = await findBuyerOrder(req, id);
      if (!order) {
        return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      }
      res.json({
        id: order.id,
        status: order.status,
        sellerId: order.sellerId || null,
        customerName: order.customerName,
        phone: order.phone,
        governorate: order.governorate,
        district: order.district,
        landmark: order.landmark,
        ...coordsPayload(order),
        parcelsCount: order.parcelsCount,
        total: toIntegerIqd(order.codAmountIqd ?? order.totalUsd),
        codAmountIqd: toIntegerIqd(order.codAmountIqd),
        currency: 'IQD',
        paymentMethod: order.paymentMethod || 'COD',
        paymentStatus: order.paymentStatus || 'NOT_REQUIRED',
        items: orderLinesFromMeta(order.paymentMeta),
        payment: publicPaymentFromMeta(order),
        canCancel: canBuyerCancel(order),
        canReturn: canBuyerReturn(order),
        cancelReason: order.paymentMeta?.cancelReason || null,
        returnReason: order.paymentMeta?.returnReason || null,
        tracking: publicTracking(order),
        createdAt: order.createdAt,
        updatedAt: order.updatedAt
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load order.' });
    }
  }

  /** Buyer cancels before dispatch (PENDING / AWAITING_PAYMENT). */
  static async cancelOrder(req: StorefrontRequest, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const reason = String(req.body?.reason || '').trim().slice(0, 240);
      const order = await findBuyerOrder(req, id);
      if (!order) return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      if (!canBuyerCancel(order)) {
        return res.status(400).json({
          error: 'This order can no longer be cancelled.',
          errorKey: 'err_order_cancel_blocked'
        });
      }

      const meta = (order.paymentMeta as any) || {};
      if (isOnlineMethod(order.paymentMethod) && order.paymentStatus === 'PENDING') {
        const captured = await PaymentWebhookController.captureIfProviderPaid(order);
        if (captured) {
          return res.status(400).json({
            error: 'This order is already paid.',
            errorKey: 'err_order_cancel_blocked'
          });
        }
      }
      const { holdLinesFromMeta, unpaidOnlineHold } = await import('../services/payments/unpaidHold.js');
      const lines = holdLinesFromMeta(meta);
      const closingCodHold =
        String(order.paymentMethod || '').toUpperCase() === 'COD' &&
        codStockHeld(meta) &&
        String(order.status || '').toUpperCase() !== 'DELIVERED';
      const nextMeta = appendTimeline(
        {
          ...meta,
          cancelledAt: new Date().toISOString(),
          cancelledBy: 'buyer',
          cancelReason: reason || null,
          sellerAlert: 'buyer_cancelled',
          ...(closingCodHold ? { stockClosedAt: new Date().toISOString() } : {})
        },
        'CANCELLED',
        { by: 'buyer', note: reason || 'Cancelled by customer' }
      );

      // Claim the open order before releasing stock. A second tap must not free the hold twice.
      const claimed = await (prisma as any).order.updateMany({
        where: {
          id: order.id,
          status: { in: ['PENDING', 'AWAITING_PAYMENT'] }
        },
        data: {
          status: 'CANCELLED',
          paymentStatus:
            order.paymentStatus === 'PENDING' ? 'CANCELLED' : order.paymentStatus,
          reservedUntil: null,
          paymentMeta: nextMeta
        }
      });
      if (!claimed?.count) {
        return res.status(400).json({
          error: 'This order can no longer be cancelled.',
          errorKey: 'err_order_cancel_blocked'
        });
      }

      if (lines.length && unpaidOnlineHold(order)) {
        await releaseStock(lines);
      }
      if (
        String(order.paymentMethod || '').toUpperCase() === 'COD' &&
        codStockHeld(meta) &&
        String(order.status || '').toUpperCase() !== 'DELIVERED'
      ) {
        const held = stockLinesFromMeta(meta);
        if (held.length) await releaseStock(held);
      }

      const updated = await (prisma as any).order.findUnique({ where: { id: order.id } });
      if (!updated) {
        return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      }

      try {
        const { publishLive } = await import('../services/liveBus.js');
        const sid = String(order.sellerId || '');
        publishLive({
          type: 'orders',
          sellerId: sid || undefined,
          payload: {
            action: 'cancel',
            id: updated.id,
            status: updated.status,
            reason: reason || null,
            source: 'buyer'
          }
        });
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        if (sid) {
          void notifySellerStaff({
            sellerId: sid,
            type: 'order_cancel',
            payload: { orderId: updated.id, action: 'cancel' }
          });
        }
      } catch {
        /* live bus optional */
      }

      try {
        const { notifyBuyerOrderUpdate } = await import('../services/buyerPush.js');
        void notifyBuyerOrderUpdate({
          buyerId: req.buyer?.id,
          orderId: updated.id,
          status: 'CANCELLED'
        });
      } catch {
        /* push optional */
      }

      res.json({
        ok: true,
        id: updated.id,
        status: updated.status,
        paymentStatus: updated.paymentStatus
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to cancel order.' });
    }
  }

  /** Buyer requests return after delivery. */
  static async requestReturn(req: StorefrontRequest, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const reason = String(req.body?.reason || '').trim().slice(0, 240);
      if (reason.length < 3) {
        return res.status(400).json({
          error: 'Please describe why you want to return this order.',
          errorKey: 'err_return_reason'
        });
      }
      const order = await findBuyerOrder(req, id);
      if (!order) return res.status(404).json({ error: 'Order not found.', errorKey: 'err_order_not_found' });
      if (!canBuyerReturn(order)) {
        return res.status(400).json({
          error: 'Returns are only available for delivered orders.',
          errorKey: 'err_order_return_blocked'
        });
      }

      const meta = (order.paymentMeta as any) || {};
      const { refundPaidWalletOrder } = await import('../services/laniBank.js');
      const refunded = await refundPaidWalletOrder(order);
      if (!refunded.ok) {
        return res.status(500).json({
          error: 'Wallet refund failed.',
          errorKey: 'err_wallet_refund'
        });
      }
      const updated = await (prisma as any).order.update({
        where: { id: order.id },
        data: {
          status: 'RETURNED',
          paymentMeta: appendTimeline(
            {
              ...meta,
              returnRequestedAt: new Date().toISOString(),
              returnReason: reason,
              returnBy: 'buyer',
              sellerAlert: 'buyer_return'
            },
            'RETURNED',
            { by: 'buyer', note: reason }
          )
        }
      });

      try {
        await applyOrderStockClose(order.id);
      } catch (err) {
        console.error('[return] stock close failed', order.id, (err as any)?.message || err);
      }

      try {
        const { publishLive } = await import('../services/liveBus.js');
        const sid = String(order.sellerId || '');
        publishLive({
          type: 'orders',
          sellerId: sid || undefined,
          payload: {
            action: 'return',
            id: updated.id,
            status: updated.status,
            reason,
            source: 'buyer'
          }
        });
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        if (sid) {
          void notifySellerStaff({
            sellerId: sid,
            type: 'order_return',
            payload: { orderId: updated.id, action: 'return' }
          });
        }
      } catch {
        /* live bus optional */
      }

      try {
        const { notifyBuyerOrderUpdate } = await import('../services/buyerPush.js');
        void notifyBuyerOrderUpdate({
          buyerId: req.buyer?.id,
          orderId: updated.id,
          status: 'RETURNED'
        });
      } catch {
        /* push optional */
      }

      res.json({
        ok: true,
        id: updated.id,
        status: updated.status
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to request return.' });
    }
  }

  /**
   * Shopping AI chatbot (Gemini). Requires buyer auth + daily quota.
   * Market Plus raises daily limit. Product search stays classical.
   */
  static async aiChat(req: StorefrontRequest, res: Response) {
    try {
      const ct = String(req.headers['content-type'] || '').toLowerCase();
      if (ct && !ct.includes('application/json')) {
        return res.status(415).json({
          error: 'Content-Type must be application/json',
          errorKey: 'err_content_type'
        });
      }
      const contentLen = Number(req.headers['content-length'] || 0);
      if (Number.isFinite(contentLen) && contentLen > 48_000) {
        return res.status(413).json({
          error: 'Request body too large',
          errorKey: 'err_body_too_large'
        });
      }
      const buyerId = req.buyer?.id;
      if (!buyerId) {
        return res.status(401).json({
          error: 'Login required for AI assistant',
          errorKey: 'err_ai_login'
        });
      }

      const { geminiConfigured } = await import('../services/geminiClient.js');
      const { getAiChatQuota, consumeAiChatQuota } = await import(
        '../services/aiChatQuota.js'
      );

      // Never burn a daily credit when Gemini is not configured.
      if (!geminiConfigured()) {
        const peek = await getAiChatQuota(buyerId);
        try {
          const { recordOpsServiceEvent } = await import(
            '../services/opsEventService.js'
          );
          await recordOpsServiceEvent({
            kind: 'ai.unavailable',
            app: 'buyer',
            buyerId,
            success: false,
            errorKey: 'err_ai_unavailable'
          });
        } catch {
          /* never block */
        }
        return res.status(503).json({
          error: 'AI assistant is temporarily unavailable',
          errorKey: 'err_ai_unavailable',
          remaining: peek.remaining,
          limit: peek.limit,
          plusActive: peek.plusActive,
          modelUsed: false
        });
      }

      // Soft quota gate before the model runs (no increment yet).
      let peek;
      try {
        peek = await getAiChatQuota(buyerId);
        if (peek.remaining <= 0) {
          return res.status(429).json({
            error: 'AI chat daily limit reached',
            errorKey: peek.plusActive ? 'err_ai_quota' : 'err_ai_plus_required',
            plusActive: peek.plusActive,
            remaining: 0,
            limit: peek.limit
          });
        }
      } catch (err: any) {
        const status = Number(err?.status) || 429;
        return res.status(status).json({
          error: 'AI chat quota exceeded',
          errorKey: err.errorKey || 'err_ai_quota',
          plusActive: Boolean(err.plusActive),
          remaining: 0,
          limit: err.limit
        });
      }

      const body = (req.body || {}) as any;
      const { runShoppingAssistant } = await import(
        '../services/aiShoppingAssistant.js'
      );
      const result = await runShoppingAssistant({
        message: body.message ?? body.q ?? '',
        history: body.history,
        locale: body.locale || req.headers['accept-language'],
        buyerId,
        focusProductIds: Array.isArray(body.focusProductIds) ? body.focusProductIds : [],
        variantId: body.variantId,
        orderId: body.orderId,
        command: body.command && typeof body.command === 'object' ? body.command : null,
        imageBase64: typeof body.imageBase64 === 'string' && body.imageBase64.length < 2_500_000
          ? body.imageBase64
          : null,
        spoken: body.spoken === true,
      });

      // Charge only when the model actually answered.
      let quota = peek;
      if (result.modelUsed) {
        try {
          quota = await consumeAiChatQuota(buyerId);
        } catch (err: any) {
          const status = Number(err?.status) || 429;
          return res.status(status).json({
            error: 'AI chat quota exceeded',
            errorKey: err.errorKey || 'err_ai_quota',
            plusActive: Boolean(err.plusActive),
            remaining: 0,
            limit: err.limit,
            modelUsed: true
          });
        }
      }

      console.info('[ai-chat]', {
        modelUsed: result.modelUsed,
        nProducts: result.productIds.length,
        tookMs: result.tookMs,
        remaining: quota.remaining,
        plusActive: quota.plusActive,
        dialect: result.dialectDetected?.family || null
      });

      return res.json({
        ...result,
        remaining: quota.remaining,
        limit: quota.limit,
        plusActive: quota.plusActive
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: 'AI chat failed',
        errorKey: err.errorKey || 'err_ai_chat'
      });
    }
  }

  /** Turn a PCM16 WAV into text with Giggy. The phone speech engine is not used. */
  static async aiTranscribe(req: StorefrontRequest, res: Response) {
    if (!req.buyer?.id) {
      return res.status(401).json({
        error: 'Login required for AI assistant',
        errorKey: 'err_ai_login'
      });
    }
    const raw = String((req.body as { wavBase64?: unknown } | undefined)?.wavBase64 || '');
    if (!raw || raw.length > 3_000_000) {
      return res.status(400).json({
        error: 'Message required',
        errorKey: 'err_ai_chat_empty'
      });
    }
    try {
      const { transcribeWithGiggy } = await import('../services/giggySpeech.js');
      const text = await transcribeWithGiggy(Buffer.from(raw, 'base64'));
      return res.json({ text });
    } catch (err: any) {
      const status = Number(err?.status) || 503;
      return res.status(status).json({
        error: 'Speech is unavailable',
        errorKey: err?.errorKey || 'err_ai_speech'
      });
    }
  }

  /** Read one reply aloud with هەڤین. Audio only. The Giggy key never leaves the server. */
  static async aiSpeak(req: StorefrontRequest, res: Response) {
    const buyerId = req.buyer?.id;
    if (!buyerId) {
      return res.status(401).json({
        error: 'Login required for AI assistant',
        errorKey: 'err_ai_login'
      });
    }
    const text = String((req.body as { text?: unknown } | undefined)?.text || '').trim();
    if (!text) {
      return res.status(400).json({
        error: 'Message required',
        errorKey: 'err_ai_chat_empty'
      });
    }
    try {
      const speech = await import('../services/giggySpeech.js');
      if (String(req.query.stream || '') === '1') {
        const pcm = await speech.openHevinPcm(text);
        res.setHeader('Content-Type', 'application/octet-stream');
        res.setHeader('Cache-Control', 'no-store');
        res.setHeader('X-Audio-Rate', '24000');
        res.flushHeaders();
        const reader = pcm.getReader();
        while (true) {
          const chunk = await reader.read();
          if (chunk.done) break;
          res.write(Buffer.from(chunk.value));
        }
        return res.end();
      }
      const audio = await speech.speakWithHevin(text);
      const wav = audio.subarray(0, 4).toString('ascii') === 'RIFF';
      res.setHeader('Content-Type', wav ? 'audio/wav' : 'audio/mpeg');
      res.setHeader('Cache-Control', 'no-store');
      res.setHeader('Content-Length', String(audio.length));
      return res.send(audio);
    } catch (err: any) {
      const status = Number(err?.status) || 503;
      return res.status(status).json({
        error: 'Speech is unavailable',
        errorKey: err?.errorKey || 'err_ai_speech'
      });
    }
  }

  /** Classical hybrid product search (lexicon + BM25 + embeddings + RRF). No live AI by default. */
  static async aiSearch(req: Request, res: Response) {
    const started = Date.now();
    try {
      const ct = String(req.headers['content-type'] || '').toLowerCase();
      if (ct && !ct.includes('application/json')) {
        return res.status(415).json({
          error: 'Content-Type must be application/json',
          errorKey: 'err_content_type'
        });
      }
      const contentLen = Number(req.headers['content-length'] || 0);
      if (Number.isFinite(contentLen) && contentLen > 2048) {
        return res.status(413).json({
          error: 'Request body too large',
          errorKey: 'err_body_too_large'
        });
      }
      const {
        validateSearchQuery,
        getSearchMemo,
        setSearchMemo
      } = await import('../services/searchGuard.js');
      const checked = validateSearchQuery((req.body as any)?.q);
      if (!checked.ok) {
        return res.status(checked.status).json({
          error: checked.error,
          errorKey: checked.errorKey
        });
      }
      const { q, qHash } = checked;

      // Gate: storefront org must exist (config), but index is marketplace-wide.
      const orgId = await resolveStorefrontOrgId();
      if (!orgId) {
        return res.status(503).json({
          error: 'Storefront organization is not configured.',
          errorKey: 'err_storefront_org'
        });
      }

      const { MARKETPLACE_SEARCH_SCOPE } = await import('../services/searchIndex.js');
      const memoHit = getSearchMemo(MARKETPLACE_SEARCH_SCOPE, q);
      if (memoHit) {
        return res.json(memoHit);
      }

      const { getSearchIndex } = await import('../services/searchIndex.js');
      const indexRows = await getSearchIndex(MARKETPLACE_SEARCH_SCOPE);
      const catalog = indexRows.map((p) => ({
        id: p.id,
        sku: p.sku,
        name: p.name,
        nameCkb: p.nameCkb,
        nameAr: p.nameAr,
        brand: p.brand,
        category: p.category,
        type: p.type,
        colors: p.colors,
        size: p.size,
        summary: p.summary,
        model: p.model,
        searchDocument: p.searchDocument,
        embedding: p.embedding
      }));

      const { aiRankProducts } = await import('../services/productI18n.js');
      const ranked = await aiRankProducts(q, catalog);
      const mode = ranked.mode === 'related' ? 'keyword' : ranked.mode;
      const body = {
        productIds: ranked.ids,
        rewrittenQuery: ranked.rewrittenQuery || q,
        mode: ranked.ids.length ? mode : 'empty',
        related: false,
        suggestions: ranked.suggestions || [],
        intent: ranked.intent || null,
        tookMs: Date.now() - started
      };
      setSearchMemo(MARKETPLACE_SEARCH_SCOPE, q, body);
      console.info('[search]', { qHash, mode: body.mode, n: ranked.ids.length, tookMs: body.tookMs });
      return res.json(body);
    } catch (err: any) {
      res.status(500).json({
        error: 'Search failed',
        errorKey: 'err_ai_search'
      });
    }
  }

  static async listAddresses(req: StorefrontRequest, res: Response) {
    try {
      const rows = await (prisma as any).buyerAddress.findMany({
        where: { buyerId: req.buyer!.id },
        orderBy: [{ isDefault: 'desc' }, { updatedAt: 'desc' }]
      });
      res.json({
        items: rows.map((a: any) => ({
          id: a.id,
          fullName: a.fullName,
          phone: a.phone,
          governorate: a.governorate,
          district: a.district,
          landmark: a.landmark,
          ...coordsPayload(a),
          isDefault: Boolean(a.isDefault)
        }))
      });
    } catch (err: any) {
      console.error('[storefront.listAddresses]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list addresses.' });
    }
  }

  static async upsertAddress(req: StorefrontRequest, res: Response) {
    try {
      const id = String(req.body?.id || '').trim();
      const fullName = String(req.body?.fullName || '').trim();
      const phone = String(req.body?.phone || '').trim();
      const governorate = String(req.body?.governorate || '').trim();
      const district = String(req.body?.district || '').trim();
      const landmark = String(req.body?.landmark || '').trim();
      const isDefault = Boolean(req.body?.isDefault);
      const parsedCoords = parseOptionalCoords(req.body);
      if (!parsedCoords.ok) {
        return res.status(400).json({ error: parsedCoords.error, errorKey: 'err_invalid_coords' });
      }
      const { latitude, longitude } = parsedCoords.coords;
      if (!fullName || !phone || !governorate || !district || !landmark) {
        return res.status(400).json({ error: 'Address fields are required.', errorKey: 'err_address_fields_required' });
      }
      if (isDefault) {
        await (prisma as any).buyerAddress.updateMany({
          where: { buyerId: req.buyer!.id },
          data: { isDefault: false }
        });
      }
      const data = {
        fullName,
        phone,
        governorate,
        district,
        landmark,
        latitude,
        longitude,
        isDefault
      };
      const row = id
        ? await (prisma as any).buyerAddress.updateMany({
            where: { id, buyerId: req.buyer!.id },
            data
          }).then(async (r: any) => {
            if (!r.count) return null;
            return (prisma as any).buyerAddress.findFirst({
              where: { id, buyerId: req.buyer!.id }
            });
          })
        : await (prisma as any).buyerAddress.create({
            data: { ...data, buyerId: req.buyer!.id }
          });
      if (!row) return res.status(404).json({ error: 'Address not found.', errorKey: 'err_address_not_found' });
      res.json({
        id: row.id,
        fullName: row.fullName,
        phone: row.phone,
        governorate: row.governorate,
        district: row.district,
        landmark: row.landmark,
        ...coordsPayload(row),
        isDefault: Boolean(row.isDefault)
      });
    } catch (err: any) {
      console.error('[storefront.upsertAddress]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to save address.' });
    }
  }

  static async deleteAddress(req: StorefrontRequest, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const r = await (prisma as any).buyerAddress.deleteMany({
        where: { id, buyerId: req.buyer!.id }
      });
      if (!r.count) return res.status(404).json({ error: 'Address not found.', errorKey: 'err_address_not_found' });
      res.json({ ok: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to delete address.' });
    }
  }

  /** Push config for apps (ntfy self-hosted and/or FCM). */
  static async pushConfig(req: StorefrontRequest, res: Response) {
    try {
      const { publicNtfyConfig, ntfyTopicForBuyer } = await import(
        '../services/ntfyPush.js'
      );
      const { isBuyerPushConfigured } = await import('../services/buyerPush.js');
      const { isFcmConfigured } = await import('../services/fcmSend.js');
      const buyerId = req.buyer?.id ? String(req.buyer.id) : '';
      const topic = buyerId ? ntfyTopicForBuyer(buyerId) : null;
      const ntfy = publicNtfyConfig({ topic });
      res.setHeader('Cache-Control', 'no-store');
      res.json({
        configured: isBuyerPushConfigured(),
        provider: isFcmConfigured() ? 'fcm+ntfy' : 'ntfy',
        fcm: { enabled: isFcmConfigured(), channelId: 'lani_orders_v2', sound: 'lani_order' },
        ntfy
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load push config.' });
    }
  }

  /** Register FCM or ntfy topic for order alerts. */
  static async registerPushToken(req: StorefrontRequest, res: Response) {
    try {
      const token = String(req.body?.token || '').trim();
      const platform = String(req.body?.platform || 'unknown').trim().slice(0, 32);
      const lang = String(req.body?.lang || req.headers['accept-language'] || 'en')
        .split(',')[0]
        .trim()
        .slice(0, 16);
      const isNtfy =
        platform.toLowerCase() === 'ntfy' ||
        token.startsWith('lani-b-') ||
        token.startsWith('ntfy:');
      if (token.length < (isNtfy ? 8 : 20)) {
        return res.status(400).json({ error: 'Invalid push token.', errorKey: 'err_push_token' });
      }
      const { upsertBuyerDeviceToken } = await import('../services/buyerPush.js');
      await upsertBuyerDeviceToken({
        buyerId: req.buyer!.id,
        token,
        platform,
        lang
      });
      res.json({ ok: true });
    } catch (err: any) {
      console.error('[storefront.registerPushToken]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to register push token.' });
    }
  }

  static async unregisterPushToken(req: StorefrontRequest, res: Response) {
    try {
      const token = String(req.body?.token || '').trim();
      if (!token) return res.json({ ok: true });
      const { removeBuyerDeviceToken } = await import('../services/buyerPush.js');
      await removeBuyerDeviceToken(req.buyer!.id, token);
      res.json({ ok: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to unregister push token.' });
    }
  }

  static async listSellerReviews(req: StorefrontRequest, res: Response) {
    try {
      const sellerId = String(req.query.sellerId || req.body?.sellerId || '').trim();
      if (!sellerId) {
        return res.status(400).json({
          error: 'sellerId is required',
          errorKey: 'err_seller_required'
        });
      }
      const seller = await (prisma as any).seller.findFirst({
        where: { id: sellerId, isActive: true },
        select: { id: true, name: true }
      });
      if (!seller) return res.status(404).json({ error: 'Supplier not found' });
      const rows = await (prisma as any).sellerReview.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' },
        take: 40,
        include: { buyer: { select: { name: true } } }
      });
      const agg = await (prisma as any).sellerReview.aggregate({
        where: { sellerId },
        _avg: { rating: true },
        _count: { _all: true }
      });
      let canReview = false;
      if (req.buyer?.id) {
        canReview = await buyerPurchasedAny(req, sellerId);
        const mine = rows.find((r: any) => r.buyerId === req.buyer!.id);
        if (mine) canReview = true;
      }
      res.json({
        sellerId,
        sellerName: seller.name || 'Supplier',
        ratingAvg: agg._avg?.rating ? Math.round(Number(agg._avg.rating) * 10) / 10 : null,
        reviewCount: Number(agg._count?._all || 0),
        canReview,
        items: rows.map((r: any) => ({
          id: r.id,
          rating: r.rating,
          comment: r.comment,
          buyerName: maskBuyerName(r.buyer?.name || 'Buyer'),
          createdAt: r.createdAt,
          mine: Boolean(req.buyer?.id && r.buyerId === req.buyer.id)
        }))
      });
    } catch (err: any) {
      console.error('[storefront.listSellerReviews]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list seller reviews.' });
    }
  }

  static async upsertSellerReview(req: StorefrontRequest, res: Response) {
    try {
      const sellerId = String(req.body?.sellerId || '').trim();
      if (!sellerId) {
        return res.status(400).json({
          error: 'sellerId is required',
          errorKey: 'err_seller_required'
        });
      }
      const seller = await (prisma as any).seller.findFirst({
        where: { id: sellerId, isActive: true },
        select: { id: true }
      });
      if (!seller) return res.status(404).json({ error: 'Supplier not found' });
      const rating = Math.round(Number(req.body?.rating) || 0);
      const comment = String(req.body?.comment || '').trim().slice(0, 500);
      if (rating < 1 || rating > 5) {
        return res.status(400).json({ error: 'Rating must be 1–5.', errorKey: 'err_review_rating' });
      }
      const purchased = await buyerPurchasedAny(req, sellerId);
      const existing = await (prisma as any).sellerReview.findUnique({
        where: { buyerId_sellerId: { buyerId: req.buyer!.id, sellerId } }
      });
      if (!purchased && !existing) {
        return res.status(403).json({
          error: 'Only customers who ordered can rate the seller.',
          errorKey: 'err_review_not_purchased'
        });
      }
      const review = await (prisma as any).sellerReview.upsert({
        where: { buyerId_sellerId: { buyerId: req.buyer!.id, sellerId } },
        create: { buyerId: req.buyer!.id, sellerId, rating, comment },
        update: { rating, comment }
      });
      res.json({ ok: true, review: { id: review.id, rating: review.rating, comment: review.comment } });
    } catch (err: any) {
      console.error('[storefront.upsertSellerReview]', err?.message || err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to save seller review.' });
    }
  }
}

async function buyerPurchasedAny(
  req: StorefrontRequest,
  sellerId: string | null
): Promise<boolean> {
  const buyer = await (prisma as any).buyer.findUnique({
    where: { id: req.buyer!.id }
  });
  const normalized = buyer?.phone ? iraqPhoneNormalize(buyer.phone) || buyer.phone : null;
  const phones = [...new Set([normalized, buyer?.phone].filter(Boolean).map(String))];
  const purchasedStatuses = ['PROCESSING', 'DISPATCHED', 'DELIVERED', 'RETURNED'] as const;
  const hit = await (prisma as any).order.findFirst({
    where: {
      sellerId,
      status: { in: [...purchasedStatuses] },
      OR: [
        { buyerId: req.buyer!.id },
        ...phones.map((phone) => ({ phone }))
      ]
    },
    select: { id: true }
  });
  return Boolean(hit);
}

async function buyerPurchasedProduct(
  req: StorefrontRequest,
  sellerId: string | null,
  productId: string
): Promise<boolean> {
  const buyer = await (prisma as any).buyer.findUnique({
    where: { id: req.buyer!.id }
  });
  const normalized = buyer?.phone ? iraqPhoneNormalize(buyer.phone) || buyer.phone : null;
  const phones = [...new Set([normalized, buyer?.phone].filter(Boolean).map(String))];

  // Must match OrderStatus enum — CONFIRMED/SHIPPED are not valid.
  const purchasedStatuses = ['PROCESSING', 'DISPATCHED', 'DELIVERED', 'RETURNED'] as const;
  const orderOwner = {
    OR: [
      { buyerId: req.buyer!.id },
      ...phones.map((phone) => ({ phone }))
    ]
  };

  const lineHit = await (prisma as any).orderLine.findFirst({
    where: {
      productId,
      order: {
        sellerId,
        status: { in: [...purchasedStatuses] },
        ...orderOwner
      }
    },
    select: { id: true }
  });
  if (lineHit) return true;

  const orders = await (prisma as any).order.findMany({
    where: {
      sellerId,
      status: { in: [...purchasedStatuses] },
      ...orderOwner
    },
    select: { paymentMeta: true },
    take: 80,
    orderBy: { createdAt: 'desc' }
  });
  for (const o of orders) {
    const lines = orderLinesFromMeta(o.paymentMeta);
    if (lines.some((l: any) => String(l.productId) === productId)) return true;
  }
  return false;
}

function maskBuyerName(name: string): string {
  const t = String(name || '').trim();
  if (!t) return 'Buyer';
  const parts = t.split(/\s+/);
  if (parts.length === 1) return `${parts[0].slice(0, 1)}***`;
  return `${parts[0]} ${parts[parts.length - 1].slice(0, 1)}.`;
}

function orderLinesFromMeta(meta: any): any[] {
  if (Array.isArray(meta?.items) && meta.items.length) return meta.items;
  if (Array.isArray(meta?.lines) && meta.lines.length) return meta.lines;
  return [];
}

function canBuyerCancel(order: any): boolean {
  const st = String(order?.status || '').toUpperCase();
  return st === 'PENDING' || st === 'AWAITING_PAYMENT';
}

function canBuyerReturn(order: any): boolean {
  return String(order?.status || '').toUpperCase() === 'DELIVERED';
}

async function findBuyerOrder(req: StorefrontRequest, id: string) {
  const buyer = await (prisma as any).buyer.findUnique({
    where: { id: req.buyer!.id }
  });
  const phone = buyer?.phone ? iraqPhoneNormalize(buyer.phone) || buyer.phone : null;
  return (prisma as any).order.findFirst({
    where: {
      id,
      OR: [
        { buyerId: req.buyer!.id },
        ...(phone ? [{ phone }, { phone: buyer.phone }] : [])
      ]
    }
  });
}

function publicPaymentFromMeta(order: any) {
  const meta = (order?.paymentMeta as any) || {};
  const inAppCard = String(meta.mode || '') === 'IN_APP_CARD';
  if (!order?.externalPaymentId && !meta.payUrl && !meta.qrCode && !inAppCard) {
    return null;
  }
  return {
    provider: order.paymentMethod,
    paymentId: order.externalPaymentId,
    mode: meta.mode || null,
    qrCode: meta.qrCode || null,
    payUrl: meta.payUrl || meta.personalAppLink || null,
    readableCode: meta.readableCode || null,
    personalAppLink: meta.personalAppLink || null,
    validUntil: meta.validUntil || order.reservedUntil || null
  };
}

function luhnOk(pan: string): boolean {
  let sum = 0;
  let alt = false;
  for (let i = pan.length - 1; i >= 0; i--) {
    let n = pan.charCodeAt(i) - 48;
    if (n < 0 || n > 9) return false;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 === 0;
}

function parseQiCardBody(body: any):
  | { ok: true; data: { paymentType: 'CARD'; pan: string; expDate: string; cvv: string; cardHolder: string } }
  | { ok: false; error: string; errorKey: string } {
  const cardHolder = String(body?.cardHolder || body?.holderName || '')
    .trim()
    .replace(/\s+/g, ' ')
    .slice(0, 64);
  const pan = String(body?.pan || body?.cardNumber || '').replace(/\D/g, '');
  const cvv = String(body?.cvv || body?.cvc || '').replace(/\D/g, '');

  let mm = String(body?.expMonth || '').replace(/\D/g, '');
  let yy = String(body?.expYear || '').replace(/\D/g, '');
  const expRaw = String(body?.expDate || body?.expiry || '').trim();
  if ((!mm || !yy) && expRaw) {
    const digits = expRaw.replace(/\D/g, '');
    if (digits.length === 4) {
      // MMYY from the form
      mm = digits.slice(0, 2);
      yy = digits.slice(2, 4);
    } else if (digits.length === 6) {
      mm = digits.slice(0, 2);
      yy = digits.slice(4, 6);
    } else {
      const m = expRaw.match(/^(\d{1,2})\s*[\/\-]\s*(\d{2,4})$/);
      if (m) {
        mm = m[1].padStart(2, '0');
        yy = m[2].length === 4 ? m[2].slice(2) : m[2];
      }
    }
  }
  mm = mm.padStart(2, '0').slice(-2);
  if (yy.length === 4) yy = yy.slice(2);
  yy = yy.padStart(2, '0').slice(-2);

  if (cardHolder.length < 2) {
    return { ok: false, error: 'Enter the cardholder name.', errorKey: 'err_qi_card_holder' };
  }
  if (pan.length < 13 || pan.length > 19 || !luhnOk(pan)) {
    return { ok: false, error: 'Enter a valid card number.', errorKey: 'err_qi_card_number' };
  }
  if (cvv.length < 3 || cvv.length > 4) {
    return { ok: false, error: 'Enter a valid CVC.', errorKey: 'err_qi_card_cvc' };
  }
  const monthNum = Number(mm);
  if (!/^\d{2}$/.test(mm) || monthNum < 1 || monthNum > 12 || !/^\d{2}$/.test(yy)) {
    return { ok: false, error: 'Enter a valid expiry (MM/YY).', errorKey: 'err_qi_card_expiry' };
  }
  // Qi expects YYMM
  const expDate = `${yy}${mm}`;
  return {
    ok: true,
    data: {
      paymentType: 'CARD',
      pan,
      expDate,
      cvv,
      cardHolder
    }
  };
}
