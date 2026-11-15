import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import { signMediaAbsoluteUrl } from '../utils/signedMedia.js';
import { inquiryMessageRestricted } from '../services/inquiryGuard.js';
import { sendContactAckEmail, sendTransactionalEmail, supportEmail } from '../services/mailService.js';
import { requestLocale, type AppLocale } from '../utils/requestLocale.js';
import { sellerPublicNames } from '../utils/sellerPublicName.js';
import { resolveSellerLogoUrl } from '../utils/storeLogo.js';
import { PLAY_APPS } from '../config/playTesting.js';
import { publicProductId, findProductByPublicRef, resolveProductId } from '../utils/productVariants.js';
import { productLaneAnd, requestDataLane, sellerLaneWhere } from '../services/dataLane.js';

const IRAQ_GOVERNORATES: Array<{ en: string; ckb: string; ar: string }> = [
  { en: 'Erbil', ckb: 'ھەولێر', ar: 'أربيل' },
  { en: 'Sulaymaniyah', ckb: 'سلێمانی', ar: 'السليمانية' },
  { en: 'Duhok', ckb: 'دھۆک', ar: 'دهوك' },
  { en: 'Halabja', ckb: 'ھەڵەبجە', ar: 'حلبجة' },
  { en: 'Baghdad', ckb: 'بەغدا', ar: 'بغداد' },
  { en: 'Basra', ckb: 'بەسرە', ar: 'البصرة' },
  { en: 'Najaf', ckb: 'نەجەف', ar: 'النجف' },
  { en: 'Karbala', ckb: 'کەربەلا', ar: 'كربلاء' },
  { en: 'Kirkuk', ckb: 'کەرکووک', ar: 'كركوك' },
  { en: 'Mosul', ckb: 'مووسڵ', ar: 'الموصل' }
];

const mediaOrigin = () =>
  String(ENV.API_PUBLIC_URL || ENV.APP_URL || 'https://api.lanicenter.com').replace(/\/$/, '');

/** Same signing rules as storefront product cards. */
function publicMediaUrl(raw: string | null | undefined): string | null {
  const u = String(raw || '').trim();
  if (!u) return null;
  if (/^https?:\/\//i.test(u) && !u.includes('/uploads/')) return u.split('?')[0];
  return signMediaAbsoluteUrl(u, mediaOrigin());
}

/** Strip seed artifacts like ". Brown #4" / leading color + trailing "#4". */
function cleanSeedDisplayName(raw: unknown): string {
  let s = String(raw || '').trim();
  if (!s) return '';
  s = s.replace(/\s*[—–-]\s*[A-Za-z][A-Za-z\s/-]*#\d+\s*$/u, '');
  s = s.replace(/\s*#\d+\s*$/u, '');
  s = s.replace(
    /^(Green|Brown|Terracotta|Emerald|White|Black|Grey|Gray|Pink|Navy|Gold|Silver|Amber|Rose|Multicolor|Floral)\s+/iu,
    ''
  );
  return s.trim() || String(raw || '').trim();
}

const PUBLIC_PROFILE_KEYS = [
  'companyName',
  'companyNameCkb',
  'companyNameAr',
  'companyLogo',
  'publicBioEn',
  'publicBioCkb',
  'publicBioAr',
  'publicCity',
  'publicCover',
  'publicWebsite',
  'publicCapabilities',
  'publicCertifications',
  'publicStaffBand',
  'publicFacilityM2',
  'publicYears',
  'publicVerified',
  'publicTopRated'
  // Never expose sysSupportPhone / sysSupportWhatsapp to buyers.
] as const;

async function settingsMapForSeller(sellerId: string) {
  const prefix = `seller:${sellerId}:`;
  const rows = await prisma.setting.findMany({
    where: {
      OR: [{ key: { in: [...PUBLIC_PROFILE_KEYS] } }, { key: { startsWith: prefix } }]
    }
  });
  const map = new Map<string, string>();
  for (const row of rows) {
    if (row.key.startsWith(prefix)) map.set(row.key.slice(prefix.length), row.value);
    else if (!map.has(row.key)) map.set(row.key, row.value);
  }
  return map;
}

function publicSellerCard(seller: any, map: Map<string, string>, lang: AppLocale) {
  const caps = String(map.get('publicCapabilities') || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  const certs = String(map.get('publicCertifications') || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  const names = sellerPublicNames(map, seller.name, lang);
  return {
    id: seller.id,
    ...names,
    logo: resolveSellerLogoUrl(map.get('companyLogo')),
    cover: publicMediaUrl(String(map.get('publicCover') || '').trim() || null),
    city: map.get('publicCity') || null,
    website: map.get('publicWebsite') || null,
    bioEn: map.get('publicBioEn') || null,
    bioCkb: map.get('publicBioCkb') || null,
    bioAr: map.get('publicBioAr') || null,
    capabilities: caps,
    certifications: certs,
    staffBand: map.get('publicStaffBand') || null,
    facilityM2: map.get('publicFacilityM2') || null,
    years: map.get('publicYears') || null,
    verified: String(map.get('publicVerified') || '').toLowerCase() === 'true',
    topRated: String(map.get('publicTopRated') || '').toLowerCase() === 'true',
    businessType: seller.businessType,
    isActive: seller.isActive !== false
  };
}

export class MarketplaceController {
  /** GET /api/storefront/suppliers */
  static async listSuppliers(req: Request, res: Response) {
    try {
      const q = String(req.query.q || '').trim().toLowerCase();
      const lang = requestLocale(req);
      const lane = requestDataLane(req as any);
      const sellers = await prisma.seller.findMany({
        where: sellerLaneWhere(lane, { isActive: true }),
        orderBy: { name: 'asc' },
        take: 80
      });
      const cards = [];
      for (const s of sellers) {
        const map = await settingsMapForSeller(s.id);
        const card = publicSellerCard(s, map, lang);
        if (q) {
          const hay = `${card.name} ${card.nameCkb} ${card.nameEn} ${card.nameAr} ${card.city || ''} ${card.bioEn || ''} ${card.bioCkb || ''}`.toLowerCase();
          if (!hay.includes(q)) continue;
        }
        cards.push(card);
      }
      res.json({ suppliers: cards });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list suppliers' });
    }
  }

  /** GET /api/storefront/suppliers/:id */
  static async getSupplier(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const lang = requestLocale(req);
      const lane = requestDataLane(req as any);
      const seller = await prisma.seller.findFirst({
        where: sellerLaneWhere(lane, { id, isActive: true })
      });
      if (!seller) return res.status(404).json({ error: 'Supplier not found' });
      const map = await settingsMapForSeller(seller.id);
      const products = await prisma.product.findMany({
        where: { sellerId: seller.id, isAvailable: true, AND: [productLaneAnd(lane)] },
        take: 24,
        orderBy: { updatedAt: 'desc' },
        include: { variants: { take: 1, orderBy: { createdAt: 'asc' } } }
      });
      const mini = products.map((p) => {
        const v = p.variants?.[0] as any;
        const sale = Number(p.salePrice ?? v?.retailPrice ?? 0);
        const list = Number(p.listPrice ?? 0);
        const rawImg = String(v?.imageUrl || p.image || '').trim();
        return {
          id: publicProductId(p),
          nameEn: p.nameEn,
          nameCkb: p.nameCkb,
          nameAr: p.nameAr,
          image: publicMediaUrl(rawImg),
          price: sale,
          listPrice: list > sale ? list : null,
          condition: p.condition,
          laniChoice: p.laniChoice,
          sampleAvailable: p.sampleAvailable,
          soldCount: p.soldCount
        };
      });
      const agg = await (prisma as any).sellerReview.aggregate({
        where: { sellerId: seller.id },
        _avg: { rating: true },
        _count: { _all: true }
      });
      const buyerId = (req as any).buyer?.id as string | undefined;
      let following = false;
      let followerCount = 0;
      try {
        followerCount = await (prisma as any).savedSeller.count({
          where: { sellerId: seller.id }
        });
      } catch { /* table may be empty */ }
      if (buyerId) {
        const saved = await (prisma as any).savedSeller.findUnique({
          where: { buyerId_sellerId: { buyerId, sellerId: seller.id } },
          select: { id: true }
        });
        following = Boolean(saved);
      }
      res.json({
        supplier: {
          ...publicSellerCard(seller, map, lang),
          ratingAvg: agg._avg?.rating
            ? Math.round(Number(agg._avg.rating) * 10) / 10
            : null,
          reviewCount: Number(agg._count?._all || 0),
          following,
          followerCount
        },
        products: mini
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load supplier' });
    }
  }

  /** GET /api/storefront/suppliers/saved — followed suppliers for buyer */
  static async listSavedSuppliers(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const rows = await (prisma as any).savedSeller.findMany({
        where: { buyerId },
        orderBy: { createdAt: 'desc' },
        include: { seller: true },
        take: 100
      });
      const suppliers = [];
      const lane = requestDataLane(req as any);
      for (const row of rows) {
        if (!row.seller || row.seller.isActive === false) continue;
        if (String(row.seller.dataLane || 'PUBLIC') !== lane) continue;
        const map = await settingsMapForSeller(row.seller.id);
        const card = publicSellerCard(row.seller, map, requestLocale(req));
        const agg = await (prisma as any).sellerReview.aggregate({
          where: { sellerId: row.seller.id },
          _avg: { rating: true },
          _count: { _all: true }
        });
        suppliers.push({
          ...card,
          ratingAvg: agg._avg?.rating
            ? Math.round(Number(agg._avg.rating) * 10) / 10
            : null,
          reviewCount: Number(agg._count?._all || 0),
          following: true
        });
      }
      res.json({ suppliers });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list saved suppliers' });
    }
  }

  /** GET /api/storefront/suppliers/saved/feed — recent products from followed sellers */
  static async listFollowingFeed(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const rows = await (prisma as any).savedSeller.findMany({
        where: { buyerId },
        select: { sellerId: true },
        take: 50
      });
      const sellerIds = rows.map((r: any) => r.sellerId);
      if (!sellerIds.length) return res.json({ products: [] });
      const lane = requestDataLane(req as any);
      const products = await prisma.product.findMany({
        where: { sellerId: { in: sellerIds }, isAvailable: true, AND: [productLaneAnd(lane)] },
        take: 48,
        orderBy: { updatedAt: 'desc' },
        include: { variants: { take: 1, orderBy: { createdAt: 'asc' } } }
      });
      const mini = products.map((p) => {
        const v = p.variants?.[0] as any;
        const sale = Number(p.salePrice ?? v?.retailPrice ?? 0);
        const rawImg = String(v?.imageUrl || p.image || '').trim();
        return {
          id: publicProductId(p),
          sellerId: p.sellerId,
          nameEn: p.nameEn,
          nameCkb: p.nameCkb,
          nameAr: p.nameAr,
          image: publicMediaUrl(rawImg),
          price: sale
        };
      });
      res.json({ products: mini });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load following feed' });
    }
  }

  /** POST /api/storefront/inquiries — anonymous buyer → seller ticket (no chat). */
  static async createInquiry(req: Request, res: Response) {
    try {
      const sellerId = String(req.body?.sellerId || '').trim();
      const productId = String(req.body?.productId || '').trim() || null;
      const message = String(req.body?.message || '').trim();
      const qty = req.body?.qty != null ? Number(req.body.qty) : null;
      const city = String(req.body?.city || '').trim() || null;
      if (!sellerId || !message) {
        return res.status(400).json({ error: 'sellerId and message are required' });
      }
      if (message.length < 3) {
        return res.status(400).json({ error: 'Message is too short.', errorKey: 'err_inquiry_short' });
      }
      if (message.length > 2000) {
        return res.status(400).json({ error: 'Message is too long.', errorKey: 'err_inquiry_long' });
      }
      if (city || inquiryMessageRestricted(message)) {
        return res.status(400).json({
          error: 'Do not include phone numbers, locations, or account names.',
          errorKey: 'err_inquiry_restricted'
        });
      }
      const lane = requestDataLane(req as any);
      const seller = await prisma.seller.findFirst({
        where: sellerLaneWhere(lane, { id: sellerId, isActive: true })
      });
      if (!seller) return res.status(404).json({ error: 'Supplier not found' });
      if (productId) {
        const p = await prisma.product.findFirst({
          where: { id: productId, sellerId, AND: [productLaneAnd(lane)] }
        });
        if (!p) return res.status(400).json({ error: 'Product does not belong to seller' });
      }
      // Never attach buyer identity — suppliers must not see who asked.
      const row = await (prisma as any).inquiry.create({
        data: {
          sellerId,
          buyerId: null,
          productId,
          message,
          qty: Number.isFinite(qty as number) && (qty as number) > 0 ? Math.floor(qty as number) : null,
          city: null,
          status: 'OPEN'
        }
      });
      void import('../services/adminPush.js').then(({ notifyPlatformOperators }) =>
        notifyPlatformOperators({
          type: 'inquiry',
          route: '/inquiries',
          sellerId,
          payload: { inquiryId: String(row.id) }
        })
      );
      res.status(201).json({
        inquiry: {
          id: row.id,
          productId: row.productId,
          qty: row.qty,
          city: row.city,
          status: row.status,
          createdAt: row.createdAt
        }
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to create inquiry' });
    }
  }

  /** POST /api/storefront/rfqs */
  static async createRfq(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id || null;
      const title = String(req.body?.title || '').trim();
      const details = String(req.body?.details || '').trim();
      if (!title || !details) return res.status(400).json({ error: 'title and details required' });
      const row = await (prisma as any).rfq.create({
        data: {
          buyerId,
          title,
          details,
          qty: req.body?.qty != null ? Number(req.body.qty) : null,
          city: String(req.body?.city || '').trim() || null,
          deadline: req.body?.deadline ? new Date(req.body.deadline) : null,
          status: 'OPEN'
        }
      });
      res.status(201).json({ rfq: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to create RFQ' });
    }
  }

  /** POST /api/storefront/suppliers/:id/save — follow/save seller */
  static async saveSupplier(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const sellerId = String(req.params.id || '');
      const lane = requestDataLane(req as any);
      const seller = await prisma.seller.findFirst({
        where: sellerLaneWhere(lane, { id: sellerId, isActive: true })
      });
      if (!seller) return res.status(404).json({ error: 'Supplier not found' });
      await (prisma as any).savedSeller.upsert({
        where: { buyerId_sellerId: { buyerId, sellerId } },
        create: { buyerId, sellerId },
        update: {}
      });
      res.json({ saved: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to save supplier' });
    }
  }

  static async unsaveSupplier(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const sellerId = String(req.params.id || '');
      await (prisma as any).savedSeller.deleteMany({ where: { buyerId, sellerId } });
      res.json({ saved: false });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to unsave' });
    }
  }

  /** GET /api/storefront/deals — Lani Deals feed */
  static async listDeals(req: Request, res: Response) {
    try {
      const now = new Date();
      const campaigns = await (prisma as any).dealCampaign.findMany({
        where: { isActive: true, startsAt: { lte: now }, endsAt: { gte: now } },
        orderBy: [{ priority: 'desc' }, { endsAt: 'asc' }],
        take: 20
      }).catch(() => []);

      const { activePromotions } = await import('../services/promotions.js');
      const dealSlots = await activePromotions(['DEALS_SLOT', 'VIDEO_FEED']).catch(() => []);
      const slotProductIds = [
        ...new Set(
          (dealSlots || [])
            .map((p: any) => String(p.productId || ''))
            .filter((id: string) => Boolean(id))
        )
      ] as string[];

      const lane = requestDataLane(req as any);
      const products = await (prisma as any).product.findMany({
        where: {
          isAvailable: true,
          AND: [
            productLaneAnd(lane),
            {
              OR: [
                { salePrice: { not: null } },
                { listPrice: { not: null } },
                { laniChoice: true },
                { dealEndsAt: { gte: now } },
                ...(slotProductIds.length ? [{ id: { in: slotProductIds } }] : [])
              ]
            }
          ]
        },
        take: 48,
        orderBy: { updatedAt: 'desc' },
        include: {
          variants: {
            select: {
              sku: true,
              retailPrice: true,
              stock: true,
              stockReserved: true,
              imageUrl: true
            }
          }
        }
      });

      const dealProducts = (products as any[])
        .map((p: any) => {
          const variants = Array.isArray(p.variants) ? p.variants : [];
          const v = variants[0];
          const sale = Number(p.salePrice ?? v?.retailPrice ?? 0);
          const list = Number(p.listPrice ?? 0);
          const pct = list > sale && sale > 0 ? Math.round(((list - sale) / list) * 100) : 0;
          const slot = (dealSlots || []).find((s: any) => s.productId === p.id);
          const stockTotal = variants.length
            ? variants.reduce(
                (sum: number, row: any) =>
                  sum + Math.max(0, Number(row.stock ?? 0) - Number(row.stockReserved ?? 0)),
                0
              )
            : Math.max(0, Number(p.stock ?? 0));
          const rawImg =
            String(p.image || '').trim() ||
            String(variants.find((row: any) => String(row?.imageUrl || '').trim())?.imageUrl || '').trim() ||
            null;
          return {
            id: publicProductId(p),
            nameEn: cleanSeedDisplayName(p.nameEn),
            nameCkb: cleanSeedDisplayName(p.nameCkb),
            nameAr: cleanSeedDisplayName(p.nameAr),
            image: publicMediaUrl(rawImg),
            videoUrl: p.videoUrl || null,
            price: sale,
            listPrice: list > sale ? list : null,
            discountPercent: pct,
            laniChoice: p.laniChoice,
            soldCount: p.soldCount,
            dealEndsAt: p.dealEndsAt,
            fastShipHours: p.fastShipHours,
            sellerId: p.sellerId,
            sponsored: Boolean(slot),
            sponsoredKind: slot?.kind || null,
            isAvailable: p.isAvailable !== false,
            stockTotal,
            inStock: stockTotal > 0 && p.isAvailable !== false
          };
        })
        .filter((p: any) => p.discountPercent > 0 || p.laniChoice || p.sponsored);

      // Prefer in-stock deals; among those, sponsored first.
      const inStockDeals = dealProducts.filter((p: any) => p.inStock);
      const ranked = (inStockDeals.length ? inStockDeals : dealProducts).sort(
        (a: any, b: any) => Number(b.sponsored) - Number(a.sponsored)
      );

      const trustStrip = [
        { key: 'trust_ship', en: 'Local delivery across Iraq', ckb: 'گەیاندنی ناوخۆیی لە عێراق', bad: 'گەھاندنا نافخۆیی ل عێراقێ', hac: 'گەھاندنا نافخۆیی ل عێراقێ', ar: 'توصيل محلي في العراق' },
        { key: 'trust_pay', en: 'Cash on delivery and local wallets', ckb: 'پارەدان لە کاتی گەیاندن و جزدانە ناوخۆییەکان', bad: 'پارەدان د کاتێ گەھاندنێ و جزدانێن نافخۆیی', hac: 'پارەدان د کاتێ گەھاندنێ و جزدانێن نافخۆیی', ar: 'الدفع عند الاستلام والمحافظ المحلية' },
        { key: 'trust_return', en: 'Clear return rules', ckb: 'ڕێسای گەڕاندنەوەی ڕوون', bad: 'ڕێسایێن زڤڕاندنێ یێن ڕوون', hac: 'ڕێسایێن زڤڕاندنێ یێن ڕوون', ar: 'قواعد إرجاع واضحة' },
        { key: 'trust_protect', en: 'Lani Center order protection', ckb: 'پاراستنی داواکاری Lani Center', bad: 'پاراستنا داخوازیا Lani Center', hac: 'پاراستنا داخوازیا Lani Center', ar: 'حماية طلبات Lani Center' }
      ];

      res.json({
        campaigns,
        products: ranked,
        trustStrip,
        serverNow: now.toISOString()
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load deals' });
    }
  }

  /** GET /api/storefront/chrome — locale/deliver-to defaults + app download */
  static async buyerChrome(req: Request, res: Response) {
    try {
      const lang = requestLocale(req);
      const flags = await (prisma as any).marketplaceFeatureFlag.findMany().catch(() => []);
      const { getMonetizationCatalog } = await import('../services/promotions.js');
      const { PromotionsController } = await import('./promotionsController.js');
      const monetization = await getMonetizationCatalog();
      const heroes = await PromotionsController.activeHeroes().catch(() => []);
      const currencyLabels = {
        IQD: { en: 'Iraqi Dinar', ckb: 'دیناری عێراقی', ar: 'الدينار العراقي' },
        USD: { en: 'US Dollar', ckb: 'دۆلاری ئەمریکی', ar: 'الدولار الأمريكي' },
        EUR: { en: 'Euro', ckb: 'یۆرۆ', ar: 'اليورو' }
      } as const;
      res.json({
        languages: [
          { code: 'ckb', label: 'کوردی' },
          { code: 'en', label: 'English' },
          { code: 'ar', label: 'العربية' }
        ],
        currencies: (['IQD', 'USD', 'EUR'] as const).map((code) => ({
          code,
          label: currencyLabels[code][lang]
        })),
        exchange: {
          usdToIqd: Number(ENV.BAZAAR_USD_IQD_RATE) || 1475,
          eurToIqd: Math.round((Number(ENV.BAZAAR_USD_IQD_RATE) || 1475) * 1.08)
        },
        governorates: IRAQ_GOVERNORATES.map((g) => g[lang]),
        appDownload: {
          playStoreUrl: PLAY_APPS.buyer.storeUrl,
          joinTestersUrl: '/join',
          deepLink: PLAY_APPS.buyer.deepLink,
          qrHint: 'Scan to install Lani Center'
        },
        featureFlags: Object.fromEntries((flags || []).map((f: any) => [f.key, f.enabled])),
        brand: ENV.OTP_BRAND_NAME || 'Lani Center',
        freeShippingThresholdIqd: monetization.freeShippingThresholdIqd,
        marketPlus: monetization.marketPlus,
        bnpl: monetization.bnpl,
        heroBanners: heroes
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load chrome' });
    }
  }

  /** Product Q&A — public list */
  static async listQuestions(req: Request, res: Response) {
    try {
      const productRef = String(req.params.id || '');
      const productId = await resolveProductId(productRef);
      if (!productId) return res.status(404).json({ error: 'Product not found' });
      const rows = await (prisma as any).productQuestion.findMany({
        where: { productId, status: { in: ['OPEN', 'ANSWERED'] } },
        orderBy: { createdAt: 'desc' },
        take: 50
      });
      res.json({ questions: rows });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list questions' });
    }
  }

  static async askQuestion(req: Request, res: Response) {
    try {
      const productRef = String(req.params.id || '');
      const question = String(req.body?.question || '').trim();
      if (!question) return res.status(400).json({ error: 'question required' });
      if (inquiryMessageRestricted(question)) {
        return res.status(400).json({
          error: 'Do not include phone numbers, locations, or account names.',
          errorKey: 'err_inquiry_restricted'
        });
      }
      const product = await findProductByPublicRef(productRef);
      if (!product?.sellerId) return res.status(404).json({ error: 'Product not found' });
      const productId = String(product.id);
      const row = await (prisma as any).productQuestion.create({
        data: {
          productId,
          sellerId: product.sellerId,
          buyerId: (req as any).buyer?.id || null,
          question,
          status: 'OPEN'
        }
      });
      res.status(201).json({ question: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to ask' });
    }
  }

  /** Seller: inquiry inbox (anonymous — no buyer identity). */
  static async sellerListInquiries(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });
      const rows = await (prisma as any).inquiry.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' },
        take: 100,
        select: {
          id: true,
          productId: true,
          qty: true,
          city: true,
          message: true,
          status: true,
          sellerReply: true,
          createdAt: true,
          updatedAt: true,
          product: {
            select: {
              id: true,
              nameEn: true,
              nameCkb: true,
              barcode: true,
              variants: { select: { sku: true }, take: 1, orderBy: { createdAt: 'asc' } }
            }
          }
        }
      });
      res.json({
        inquiries: rows.map((r: any) => ({
          id: r.id,
          productId: r.productId,
          productName: r.product?.nameCkb || r.product?.nameEn || null,
          productSku:
            r.product?.variants?.[0]?.sku || r.product?.barcode || null,
          qty: r.qty,
          city: r.city,
          message: r.message,
          status: r.status,
          sellerReply: r.sellerReply,
          createdAt: r.createdAt,
          updatedAt: r.updatedAt,
          from: 'Anonymous buyer'
        }))
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list inquiries' });
    }
  }

  static async sellerReplyInquiry(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      const id = String(req.params.id || '');
      const reply = String(req.body?.sellerReply || req.body?.reply || '').trim();
      const status = String(req.body?.status || 'ANSWERED').trim();
      if (!sellerId || !reply) return res.status(400).json({ error: 'reply required' });
      const row = await (prisma as any).inquiry.updateMany({
        where: { id, sellerId },
        data: { sellerReply: reply, status, updatedAt: new Date() }
      });
      if (!row.count) return res.status(404).json({ error: 'Inquiry not found' });
      res.json({ ok: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to reply' });
    }
  }

  /** Seller shipping zones */
  static async sellerListShippingZones(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });
      const rows = await (prisma as any).shippingZone.findMany({ where: { sellerId }, orderBy: { governorate: 'asc' } });
      res.json({ zones: rows });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed' });
    }
  }

  static async sellerUpsertShippingZone(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });
      const governorate = String(req.body?.governorate || '').trim();
      if (!governorate) return res.status(400).json({ error: 'governorate required' });
      const id = String(req.body?.id || '').trim();
      const data = {
        sellerId,
        governorate,
        district: String(req.body?.district || '').trim() || null,
        feeIqd: Math.max(0, Number(req.body?.feeIqd) || 0),
        etaHoursMin: req.body?.etaHoursMin != null ? Number(req.body.etaHoursMin) : null,
        etaHoursMax: req.body?.etaHoursMax != null ? Number(req.body.etaHoursMax) : null,
        codAllowed: req.body?.codAllowed !== false
      };
      let row;
      if (id) {
        const updated = await (prisma as any).shippingZone.updateMany({
          where: { id, sellerId },
          data
        });
        if (!updated?.count) {
          return res.status(404).json({ error: 'Shipping zone not found', errorKey: 'err_shipping_zone_not_found' });
        }
        row = await (prisma as any).shippingZone.findFirst({ where: { id, sellerId } });
      } else {
        row = await (prisma as any).shippingZone.create({ data });
      }
      res.json({ zone: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed' });
    }
  }

  /** Loyalty stub */
  static async getLoyalty(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const row = await (prisma as any).loyaltyAccount.upsert({
        where: { buyerId },
        create: { buyerId, points: 0, tier: 'BRONZE' },
        update: {}
      });
      res.json({ loyalty: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed' });
    }
  }

  /** Order protection content (static trust center) */
  static async orderProtection(_req: Request, res: Response) {
    res.json({
      title: { en: 'Lani Center order protection', ckb: 'پاراستنی داواکاری Lani Center', bad: 'پاراستنا داخوازیا Lani Center', hac: 'پاراستنا داخوازیا Lani Center', ar: 'حماية طلبات Lani Center' },
      sections: [
        {
          id: 'payments',
          en: 'Secure payments by cash on delivery and connected local wallets (FIB, FastPay, ZainCash, Qi).',
          ckb: 'پارەدانی سەلامەت بە پارەدان لە کاتی گەیاندن و جزدانە ناوخۆییەکان (FIB، FastPay، ZainCash، Qi).',
          bad: 'پارەدانا پارێزایی ب پارەدانا کاتی گەھاندنێ و جزدانێن نافخۆیی (FIB، FastPay، ZainCash، Qi).',
          hac: 'پارەدانا پارێزایی ب پارەدانا کاتی گەھاندنێ و جزدانێن نافخۆیی (FIB، FastPay، ZainCash، Qi).',
          ar: 'مدفوعات آمنة عبر الدفع عند الاستلام والمحافظ المحلية (FIB وFastPay وZainCash وQi).'
        },
        {
          id: 'refunds',
          en: 'Refunds when items are missing, damaged, or not as described, under the seller return rules.',
          ckb: 'گەڕاندنەوەی پارە بۆ کاڵای ونبوو، زیانلێکەوتوو، یان جیاواز لە وەسف، بەپێی ڕێسای گەڕاندنەوەی فرۆشیار.',
          bad: 'زڤڕاندنا پارەی بو کاڵایێن ون، زیانلێکەفتی، یان جیا ژ وەسفێ، ب گۆرەیا ڕێسایێن زڤڕاندنێ یێن فرۆشیاری.',
          hac: 'زڤڕاندنا پارەی بو کاڵایێن ون، زیانلێکەفتی، یان جیا ژ وەسفێ، ب گۆرەیا ڕێسایێن زڤڕاندنێ یێن فرۆشیاری.',
          ar: 'يُرد المبلغ عند النقص أو التلف أو اختلاف الوصف، وفق قواعد الإرجاع لدى البائع.'
        },
        {
          id: 'support',
          en: 'Help is a ticket, not a chat with the supplier. Open it from your order.',
          ckb: 'یارمەتی تیکەتە، چاتی فرۆشیار نییە. لە داواکارییەکەتەوە بیکەرەوە.',
          bad: 'ھاریکاری تیکەتە، چاتا فرۆشیاری نینە. ژ داخوازیا خۆ ڤەکە.',
          hac: 'ھاریکاری تیکەتە، چاتا فرۆشیاری نینە. ژ داخوازیا خۆ ڤەکە.',
          ar: 'المساعدة تذكرة، وليست محادثة مع المورد. افتحها من طلبك.'
        },
        {
          id: 'privacy',
          en: 'We do not give your phone number to sellers for spam. Delivery details go only to the seller who fulfills the order.',
          ckb: 'ژمارەی مۆبایلەکەت بۆ نامەی نەخوازراو نادرێت بە فرۆشیاران. وردەکاریی گەیاندن تەنھا دەچێتە لای ئەو فرۆشیارەی داواکارییەکە جێبەجێ دەکات.',
          bad: 'ژمارا مۆبایلا تە بو نامێن نەڤێت ناھێتە دان بۆ فرۆشیاران. وردەکارییا گەھاندنێ تەنھا دچیتە لایێ ئەوێ فرۆشیاری کو داخوازیێ جێبەجێ دکەت.',
          hac: 'ژمارا مۆبایلا تە بو نامێن نەڤێت ناھێتە دان بۆ فرۆشیاران. وردەکارییا گەھاندنێ تەنھا دچیتە لایێ ئەوێ فرۆشیاری کو داخوازیێ جێبەجێ دکەت.',
          ar: 'لا نعطي رقم هاتفك للبائعين من أجل الرسائل المزعجة. تفاصيل التوصيل تذهب فقط إلى البائع الذي ينفّذ الطلب.'
        }
      ]
    });
  }

  /** Platform: set verified / top rated flags via settings */
  static async platformSetSupplierFlags(req: Request, res: Response) {
    try {
      const sellerId = String(req.params.id || '');
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Not found' });
      const updates: Array<{ key: string; value: string }> = [];
      if (req.body?.verified != null) {
        updates.push({ key: `seller:${sellerId}:publicVerified`, value: String(!!req.body.verified) });
      }
      if (req.body?.topRated != null) {
        updates.push({ key: `seller:${sellerId}:publicTopRated`, value: String(!!req.body.topRated) });
      }
      if (req.body?.posEnabled != null) {
        updates.push({
          key: `seller:${sellerId}:posEnabled`,
          value: String(!!req.body.posEnabled),
        });
      }
      for (const u of updates) {
        await prisma.setting.upsert({
          where: { key: u.key },
          create: u,
          update: { value: u.value }
        });
      }
      try {
        const { writePlatformAudit } = await import('./platformShared.js');
        await writePlatformAudit(req, 'supplier.flags', 'Seller', sellerId, {
          verified: req.body?.verified,
          topRated: req.body?.topRated,
          posEnabled: req.body?.posEnabled,
        });
      } catch {
        /* optional */
      }
      res.json({ ok: true, updates: updates.length });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed' });
    }
  }

  /** Recompute soldCount from delivered order lines (metrics job hook) */
  static async recomputeProductMetrics(_req: Request, res: Response) {
    try {
      const products = await prisma.product.findMany({ select: { id: true } });
      let updated = 0;
      for (const p of products) {
        const agg = await (prisma as any).orderItem.aggregate({
          where: {
            productId: p.id,
            order: { status: { in: ['DELIVERED', 'COMPLETED'] as any } }
          },
          _sum: { quantity: true }
        }).catch(() => null);
        const sold = Number(agg?._sum?.quantity || 0);
        await prisma.product.update({ where: { id: p.id }, data: { soldCount: sold } as any });
        updated += 1;
      }
      res.json({ updated });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed' });
    }
  }

  /** Phase stubs: structured readiness for later verticals / driver / fintech / community */
  static async roadmapStatus(_req: Request, res: Response) {
    res.json({
      phases: {
        p0_schema: true,
        p1_chrome: true,
        p2_deals: true,
        p3_search: true,
        p4_directory: true,
        p5_pdp_trust: true,
        p6_reviews_reco: true,
        p7_rfq: true,
        p8_samples_live: true,
        p9_logistics: true,
        p10_loyalty: true,
        p11_seller_ops: true,
        p12_ai_search: true,
        p13_harden: true,
        p14_verticals: true,
        p15_driver: true,
        p16_fintech: true,
        p17_community: true
      },
      chatDisabled: true,
      docs: '/docs/MARKETPLACE.md'
    });
  }

  /** POST /api/storefront/supplier-applications — public become-a-supplier form */
  static async createSupplierApplication(req: Request, res: Response) {
    try {
      const contactName = String(req.body?.contactName || '').trim();
      const businessName = String(req.body?.businessName || '').trim();
      const phone = String(req.body?.phone || '').trim().replace(/\s+/g, '');
      const email = String(req.body?.email || '').trim() || null;
      const city = String(req.body?.city || '').trim() || null;
      const categories = String(req.body?.categories || '').trim();
      const message = String(req.body?.message || '').trim() || null;
      const { parseSupplierSignupType, isSupplierSignupType } = await import(
        '../services/sellerBusinessTypes.js'
      );
      const businessTypeRaw = String(req.body?.businessType || '').trim().toUpperCase();
      if (!isSupplierSignupType(businessTypeRaw)) {
        return res.status(400).json({
          error: 'Only wholesaler or divider can apply (retail stores are not accepted as suppliers)',
          errorKey: 'err_supplier_type_retail_blocked'
        });
      }
      const businessType = parseSupplierSignupType(businessTypeRaw);

      if (contactName.length < 2) {
        return res.status(400).json({ error: 'contactName required' });
      }
      if (businessName.length < 2) {
        return res.status(400).json({ error: 'businessName required' });
      }
      if (phone.length < 8) {
        return res.status(400).json({ error: 'phone required' });
      }
      if (categories.length < 2) {
        return res.status(400).json({ error: 'categories required' });
      }
      if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        return res.status(400).json({ error: 'invalid email' });
      }

      // Soft duplicate guard: same phone with an open application in last 7 days.
      const weekAgo = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000);
      const existing = await (prisma as any).supplierApplication.findFirst({
        where: {
          phone,
          status: { in: ['PENDING', 'REVIEWING'] },
          createdAt: { gte: weekAgo }
        },
        orderBy: { createdAt: 'desc' }
      });
      if (existing) {
        return res.status(200).json({
          application: existing,
          duplicate: true,
          message: 'Application already received'
        });
      }

      const row = await (prisma as any).supplierApplication.create({
        data: {
          contactName: contactName.slice(0, 120),
          businessName: businessName.slice(0, 160),
          phone: phone.slice(0, 32),
          email: email ? email.slice(0, 160) : null,
          city: city ? city.slice(0, 80) : null,
          categories: categories.slice(0, 400),
          message: message ? message.slice(0, 2000) : null,
          businessType,
          status: 'PENDING'
        }
      });

      // Branded contact-ack when applicant left an email (non-blocking on mail failure).
      if (email) {
        try {
          await sendContactAckEmail({
            to: email,
            userName: contactName,
            locale: String(req.body?.locale || req.headers['accept-language'] || 'en'),
          });
        } catch (mailErr: any) {
          console.warn('[mail] supplier-application ack failed:', mailErr?.message || mailErr);
        }
      }

      void import('../services/adminPush.js').then(({ notifyPlatformOperators }) =>
        notifyPlatformOperators({
          type: 'application',
          route: '/supplier-applications',
          payload: { applicationId: String(row.id) }
        })
      );
      res.status(201).json({ application: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to submit application' });
    }
  }

  /** POST /api/storefront/contact — public contact form → ack to user + notify support */
  static async submitContact(req: Request, res: Response) {
    try {
      const name = String(req.body?.name || req.body?.contactName || '').trim();
      const email = String(req.body?.email || '').trim();
      const message = String(req.body?.message || '').trim();
      const locale = String(req.body?.locale || req.headers['accept-language'] || 'en');

      if (name.length < 2) {
        return res.status(400).json({ error: 'name required', errorKey: 'err_contact_name' });
      }
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        return res.status(400).json({ error: 'valid email required', errorKey: 'err_contact_email' });
      }
      if (message.length < 5) {
        return res.status(400).json({ error: 'message required', errorKey: 'err_contact_message' });
      }

      const support = supportEmail();
      try {
        await sendTransactionalEmail({
          to: support,
          subject: `[Lani Center] Contact from ${name.slice(0, 80)}`,
          text: `From: ${name} <${email}>\n\n${message.slice(0, 4000)}`,
          html: `<p><b>From:</b> ${name} &lt;${email}&gt;</p><pre style="white-space:pre-wrap;font-family:inherit">${message
            .slice(0, 4000)
            .replace(/&/g, '&amp;')
            .replace(/</g, '&lt;')}</pre>`,
        });
      } catch (mailErr: any) {
        console.warn('[mail] contact notify failed:', mailErr?.message || mailErr);
        return res.status(502).json({ error: 'Could not deliver message', errorKey: 'err_contact_send' });
      }

      try {
        await sendContactAckEmail({ to: email, userName: name, locale });
      } catch (mailErr: any) {
        console.warn('[mail] contact ack failed:', mailErr?.message || mailErr);
      }

      return res.status(200).json({ ok: true });
    } catch (err: any) {
      console.error(err);
      return res.status(500).json({ errorKey: 'err_generic', error: 'Failed to submit contact' });
    }
  }

  /** GET /api/supplier-applications — admin review queue */
  static async listSupplierApplications(req: Request, res: Response) {
    try {
      const status = String(req.query?.status || '').trim();
      const where = status ? { status } : {};
      const rows = await (prisma as any).supplierApplication.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: 200
      });
      res.json({ applications: rows });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list applications' });
    }
  }

  /** PATCH /api/supplier-applications/:id — update status / admin note */
  static async updateSupplierApplication(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      if (!id) return res.status(400).json({ error: 'id required' });
      const status = String(req.body?.status || '').trim().toUpperCase();
      const adminNote = req.body?.adminNote != null
        ? String(req.body.adminNote).trim().slice(0, 2000)
        : undefined;
      const allowed = new Set(['PENDING', 'REVIEWING', 'APPROVED', 'REJECTED']);
      if (status && !allowed.has(status)) {
        return res.status(400).json({ error: 'invalid status' });
      }
      const data: Record<string, unknown> = { updatedAt: new Date() };
      if (status) data.status = status;
      if (adminNote !== undefined) data.adminNote = adminNote || null;
      const row = await (prisma as any).supplierApplication.update({
        where: { id },
        data
      });
      res.json({ application: row });
    } catch (err: any) {
      if (String(err?.code) === 'P2025') {
        return res.status(404).json({ error: 'Application not found' });
      }
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to update application' });
    }
  }
}

/** Enrich storefront public product with marketplace fields */
export function enrichPublicProductMarketplace(p: any, base: any) {
  const list = Number(p.listPrice ?? 0);
  const saleExplicit = p.salePrice != null ? Number(p.salePrice) : null;
  const sale = saleExplicit != null && saleExplicit > 0 ? saleExplicit : Number(base.price || 0);
  const compareAt = list > sale && sale > 0 ? list : null;
  const discountPercent =
    compareAt && sale > 0 ? Math.max(0, Math.round(((compareAt - sale) / compareAt) * 100)) : 0;
  return {
    ...base,
    condition: p.condition || 'NEW',
    listPrice: compareAt,
    salePrice: saleExplicit,
    compareAtPrice: compareAt,
    discountPercent,
    laniChoice: !!p.laniChoice,
    fastShipHours: p.fastShipHours ?? null,
    sampleAvailable: !!p.sampleAvailable,
    soldCount: Number(p.soldCount || 0),
    reorderRate: p.reorderRate ?? null,
    inTheBox: p.inTheBox || null,
    warrantyText: p.warrantyText || null,
    keyAttributes: p.keyAttributes || null,
    customization: p.customization || null,
    dealEndsAt: p.dealEndsAt || null
  };
}
