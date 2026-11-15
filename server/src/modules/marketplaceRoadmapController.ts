import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import { requestLocale } from '../utils/requestLocale.js';
import { sellerPublicNames } from '../utils/sellerPublicName.js';
import { resolveSellerLogoUrl } from '../utils/storeLogo.js';
import { signMediaAbsoluteUrl } from '../utils/signedMedia.js';
import {
  publicProductId,
  findProductByPublicRef,
  resolveProductId,
  resolveProductIds
} from '../utils/productVariants.js';
import { productLaneAnd, requestDataLane, sellerLaneWhere } from '../services/dataLane.js';

const PRODUCT_INCLUDE = { variants: { take: 1, orderBy: { createdAt: 'asc' as const } } };

const mediaOrigin = () =>
  String(ENV.API_PUBLIC_URL || ENV.APP_URL || 'https://api.lanicenter.com').replace(/\/$/, '');

/** Same signing rules as storefront / marketplace product cards. */
function publicMediaUrl(raw: string | null | undefined): string | null {
  const u = String(raw || '').trim();
  if (!u) return null;
  if (/^https?:\/\//i.test(u) && !u.includes('/uploads/')) return u.split('?')[0];
  return signMediaAbsoluteUrl(u, mediaOrigin());
}

function productMiniCard(p: any) {
  const v = p.variants?.[0];
  const sale = Number(p.salePrice ?? v?.retailPrice ?? 0);
  const list = Number(p.listPrice ?? 0);
  const lcId = publicProductId(p);
  const stock = Math.max(0, Number(v?.stock ?? p.stock ?? 0));
  const reserved = Math.max(0, Number(v?.stockReserved ?? 0));
  const available = Math.max(0, stock - reserved);
  const rawImage = String(v?.imageUrl || p.image || '').trim();
  return {
    id: lcId,
    sku: lcId,
    nameEn: p.nameEn,
    nameCkb: p.nameCkb,
    nameAr: p.nameAr,
    image: publicMediaUrl(rawImage),
    brand: p.brand,
    category: p.category,
    condition: p.condition || 'NEW',
    price: sale,
    listPrice: list > sale ? list : null,
    compareAtPrice: list > sale ? list : null,
    laniChoice: !!p.laniChoice,
    sampleAvailable: !!p.sampleAvailable,
    soldCount: Number(p.soldCount || 0),
    sellerId: p.sellerId,
    ratingAvg: p._ratingAvg ?? null,
    isAvailable: p.isAvailable !== false,
    inStock: available > 0 && p.isAvailable !== false,
    stockTotal: available
  };
}

async function settingsMapForSeller(sellerId: string) {
  const prefix = `seller:${sellerId}:`;
  const rows = await prisma.setting.findMany({
    where: {
      OR: [
        { key: { in: ['companyName', 'companyNameCkb', 'companyNameAr', 'companyLogo', 'publicCity', 'publicVerified', 'publicTopRated'] } },
        { key: { startsWith: prefix } }
      ]
    }
  });
  const map = new Map<string, string>();
  for (const row of rows) {
    if (row.key.startsWith(prefix)) map.set(row.key.slice(prefix.length), row.value);
    else if (!map.has(row.key)) map.set(row.key, row.value);
  }
  return map;
}

function supplierMiniCard(seller: any, map: Map<string, string>, lang: ReturnType<typeof requestLocale>) {
  const names = sellerPublicNames(map, seller.name, lang);
  return {
    id: seller.id,
    ...names,
    logo: resolveSellerLogoUrl(map.get('companyLogo')),
    city: map.get('publicCity') || null,
    verified: String(map.get('publicVerified') || '').toLowerCase() === 'true',
    topRated: String(map.get('publicTopRated') || '').toLowerCase() === 'true',
    businessType: seller.businessType,
    isActive: seller.isActive !== false
  };
}

function parsePageLimit(req: Request) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(48, Math.max(1, Number(req.query.limit) || 24));
  return { page, limit, skip: (page - 1) * limit };
}

const REVIEW_TOPIC_KEYWORDS: Record<string, string[]> = {
  quality: ['quality', 'durable', 'solid', 'جودة', 'کوالێتی'],
  shipping: ['shipping', 'delivery', 'fast', 'گەیاندن', 'توصيل'],
  value: ['value', 'price', 'worth', 'نرخ', 'سعر'],
  packaging: ['packaging', 'packed', 'box', 'پاکەت', 'تغليف'],
  authenticity: ['authentic', 'genuine', 'original', 'أصلي', 'ڕەسەن']
};

export class MarketplaceRoadmapController {
  /** GET /api/storefront/marketplace/search */
  static async searchMarketplace(req: Request, res: Response) {
    try {
      const mode = String(req.query.mode || 'products').toLowerCase() === 'suppliers' ? 'suppliers' : 'products';
      const q = String(req.query.q || '').trim();
      const category = String(req.query.category || '').trim();
      const brand = String(req.query.brand || '').trim();
      const condition = String(req.query.condition || '').trim();
      const minPrice = Number(req.query.minPrice);
      const maxPrice = Number(req.query.maxPrice);
      const ratingMin = Number(req.query.ratingMin);
      const laniChoice = String(req.query.laniChoice || '') === '1' || String(req.query.laniChoice || '').toLowerCase() === 'true';
      const sampleAvailable =
        String(req.query.sampleAvailable || '') === '1' ||
        String(req.query.sampleAvailable || '').toLowerCase() === 'true';
      const sort = String(req.query.sort || 'relevance');
      const { page, limit, skip } = parsePageLimit(req);

      const lane = requestDataLane(req as any);

      if (mode === 'suppliers') {
        const sellers = await prisma.seller.findMany({
          where: sellerLaneWhere(lane, { isActive: true }),
          orderBy: { name: 'asc' },
          take: 200
        });
        let cards = [];
        const lang = requestLocale(req);
        for (const s of sellers) {
          const map = await settingsMapForSeller(s.id);
          const card = supplierMiniCard(s, map, lang);
          if (q) {
            const hay = `${card.name} ${card.nameCkb} ${card.nameEn} ${card.city || ''}`.toLowerCase();
            if (!hay.includes(q.toLowerCase())) continue;
          }
          cards.push(card);
        }
        const total = cards.length;
        cards = cards.slice(skip, skip + limit);
        return res.json({
          mode: 'suppliers',
          facets: { brands: [], conditions: [], categories: [], priceRange: { min: 0, max: 0 } },
          items: cards,
          total,
          page,
          limit
        });
      }

      const where: any = { isAvailable: true, AND: [productLaneAnd(lane)] };
      if (q) {
        where.AND.push({
          OR: [
            { nameEn: { contains: q, mode: 'insensitive' } },
            { nameCkb: { contains: q, mode: 'insensitive' } },
            { nameAr: { contains: q, mode: 'insensitive' } },
            { brand: { contains: q, mode: 'insensitive' } },
            { category: { contains: q, mode: 'insensitive' } },
            { searchDocument: { contains: q, mode: 'insensitive' } }
          ]
        });
      }
      if (category) where.category = { equals: category, mode: 'insensitive' };
      if (brand) where.brand = { equals: brand, mode: 'insensitive' };
      if (condition) where.condition = condition.toUpperCase();
      if (laniChoice) where.laniChoice = true;
      if (sampleAvailable) where.sampleAvailable = true;

      let orderBy: any = { updatedAt: 'desc' };
      if (sort === 'newest') orderBy = { createdAt: 'desc' };
      if (sort === 'bestselling') orderBy = { soldCount: 'desc' };

      const [rows, total] = await Promise.all([
        (prisma as any).product.findMany({
          where,
          include: PRODUCT_INCLUDE,
          orderBy,
          skip,
          take: limit
        }),
        (prisma as any).product.count({ where })
      ]);

      let items = rows.map((p: any) => productMiniCard(p));

      if (Number.isFinite(minPrice) && minPrice > 0) {
        items = items.filter((p: { price: number }) => p.price >= minPrice);
      }
      if (Number.isFinite(maxPrice) && maxPrice > 0) {
        items = items.filter((p: { price: number }) => p.price <= maxPrice);
      }
      if (Number.isFinite(ratingMin) && ratingMin > 0) {
        const rated = await Promise.all(
          rows.map(async (raw: any) => {
            const p = productMiniCard(raw);
            const agg = await (prisma as any).productReview.aggregate({
              where: { productId: raw.id },
              _avg: { rating: true }
            });
            return { ...p, ratingAvg: agg._avg.rating };
          })
        );
        items = rated.filter((p) => (p.ratingAvg || 0) >= ratingMin);
      }
      if (sort === 'price_asc') items.sort((a: { price: number }, b: { price: number }) => a.price - b.price);
      if (sort === 'price_desc') items.sort((a: { price: number }, b: { price: number }) => b.price - a.price);
      if (sort === 'rating') items.sort((a: { ratingAvg?: number | null }, b: { ratingAvg?: number | null }) => (b.ratingAvg || 0) - (a.ratingAvg || 0));

      const facetRows = await (prisma as any).product.findMany({
        where: { isAvailable: true, AND: [productLaneAnd(lane)] },
        select: { brand: true, condition: true, category: true, salePrice: true, listPrice: true },
        take: 500
      });
      const brands = [...new Set(facetRows.map((r: any) => r.brand).filter(Boolean))].sort();
      const conditions = [...new Set(facetRows.map((r: any) => r.condition || 'NEW'))].sort();
      const categories = [...new Set(facetRows.map((r: any) => r.category).filter(Boolean))].sort();
      const prices = facetRows
        .map((r: any) => Number(r.salePrice ?? r.listPrice ?? 0))
        .filter((n: number) => n > 0);
      const priceRange = {
        min: prices.length ? Math.min(...prices) : 0,
        max: prices.length ? Math.max(...prices) : 0
      };

      res.json({ mode: 'products', facets: { brands, conditions, categories, priceRange }, items, total, page, limit });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Search failed' });
    }
  }

  /** POST /api/storefront/marketplace/image-search */
  static async imageSearch(req: Request, res: Response) {
    try {
      const buyerId = String((req as any).buyer?.id || '').trim();
      if (!buyerId) {
        return res.status(401).json({
          error: 'Sign in required.',
          errorKey: 'err_ai_login',
        });
      }
      const { assertBuyerMarketPlus } = await import('../services/entitlements.js');
      await assertBuyerMarketPlus(buyerId);
      const imageBase64 = req.body?.imageBase64;
      const imageUrl = req.body?.imageUrl;
      if (!imageBase64 && !imageUrl) {
        return res.status(400).json({ error: 'imageBase64 or imageUrl required' });
      }
      let buf: Buffer | null = null;
      if (imageBase64) {
        const raw = String(imageBase64);
        const b64 = raw.includes(',') ? raw.split(',').pop() || '' : raw;
        buf = Buffer.from(b64, 'base64');
      }
      if (!buf || buf.length < 64) {
        return res.status(400).json({
          error: 'Image could not be read.',
          errorKey: 'err_image_search_index',
        });
      }
      const { rankProductsByPhoto } = await import('../services/visualHashSearch.js');
      const lane = requestDataLane(req as any);
      const rows = await rankProductsByPhoto({ image: buf, lane, take: 12 });
      if (!rows.length) {
        return res.json({
          mode: 'visual',
          items: [],
          errorKey: 'err_image_search_index',
        });
      }
      res.json({
        mode: 'visual',
        items: rows.map(productMiniCard),
      });
    } catch (err: any) {
      console.error(err);
      const status = Number(err?.status) || 500;
      const client = status >= 400 && status < 500;
      res.status(client ? status : 500).json({
        error: 'Image search failed',
        errorKey: err?.errorKey || 'err_image_search_index',
      });
    }
  }

  /** GET /api/storefront/products/:id/offers */
  static async conditionOffers(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const anchor = await findProductByPublicRef(id, {
        include: PRODUCT_INCLUDE
      });
      if (!anchor) return res.status(404).json({ error: 'Product not found' });
      const anchorUuid = String(anchor.id);
      const anchorPublicId = publicProductId(anchor);

      const barcode = String((anchor as any).barcode || '').trim();
      const or: any[] = [{ nameEn: { equals: anchor.nameEn, mode: 'insensitive' } }];
      if (barcode) or.push({ barcode });

      const lane = requestDataLane(req as any);
      const siblings = await (prisma as any).product.findMany({
        where: { isAvailable: true, AND: [productLaneAnd(lane)], OR: or },
        include: PRODUCT_INCLUDE,
        orderBy: [{ condition: 'asc' }, { salePrice: 'asc' }]
      });

      const offers = siblings.map((p: any) => ({
        productId: publicProductId(p),
        sellerId: p.sellerId,
        condition: p.condition || 'NEW',
        price: Number(p.salePrice ?? p.variants?.[0]?.retailPrice ?? 0),
        laniChoice: !!p.laniChoice,
        sampleAvailable: !!p.sampleAvailable,
        isAnchor: p.id === anchorUuid
      }));

      res.json({
        anchorProductId: anchorPublicId,
        matchKey: barcode || anchor.nameEn,
        offers
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load offers' });
    }
  }

  /** POST /api/storefront/recent-views */
  static async recentViews(req: Request, res: Response) {
    try {
      const productIds = Array.isArray(req.body?.productIds)
        ? req.body.productIds.map(String).filter(Boolean).slice(0, 24)
        : [];
      if (!productIds.length) return res.json({ items: [] });

      const lane = requestDataLane(req as any);
      const resolved = await resolveProductIds(productIds);
      const rows = resolved.length
        ? await (prisma as any).product.findMany({
            where: { id: { in: resolved }, isAvailable: true, AND: [productLaneAnd(lane)] },
            include: PRODUCT_INCLUDE
          })
        : [];
      const publicOrder = new Map<string, number>();
      for (let i = 0; i < productIds.length; i += 1) {
        const ref = productIds[i];
        publicOrder.set(ref.toUpperCase(), i);
      }
      const items = rows
        .map((p: any) => productMiniCard(p))
        .sort((a: { id: string }, b: { id: string }) => {
          const ai = publicOrder.get(String(a.id).toUpperCase()) ?? 999;
          const bi = publicOrder.get(String(b.id).toUpperCase()) ?? 999;
          return ai - bi;
        });

      res.json({ items });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load recent views' });
    }
  }

  /** GET /api/storefront/reco-rail */
  static async recoRail(req: Request, res: Response) {
    try {
      const productId = String(req.query.productId || '').trim();
      let category: string | null = null;
      if (productId) {
        const p = await findProductByPublicRef(productId, { select: { category: true } });
        category = p?.category || null;
      }

      const lane = requestDataLane(req as any);
      const where: any = { isAvailable: true, AND: [productLaneAnd(lane)] };
      if (category) where.category = { equals: category, mode: 'insensitive' };
      const excludeUuid = productId ? await resolveProductId(productId) : null;
      if (excludeUuid) where.NOT = { id: excludeUuid };

      const rows = await (prisma as any).product.findMany({
        where,
        include: PRODUCT_INCLUDE,
        orderBy: [{ laniChoice: 'desc' }, { soldCount: 'desc' }],
        take: 16
      });

      const publicProductRef = excludeUuid
        ? publicProductId(
            (await (prisma as any).product.findFirst({
              where: { id: excludeUuid },
              include: PRODUCT_INCLUDE
            })) || { id: productId }
          )
        : productId || null;

      res.json({
        productId: publicProductRef,
        category,
        items: rows.map((p: any, i: number) => ({
          ...productMiniCard(p),
          sponsored: i < 2
        }))
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load recommendations' });
    }
  }

  /** GET /api/storefront/products/:id/review-topics */
  static async reviewTopics(req: Request, res: Response) {
    try {
      const productRef = String(req.params.id || '');
      const resolved = await resolveProductId(productRef);
      if (!resolved) return res.status(404).json({ error: 'Product not found' });
      const reviews = await (prisma as any).productReview.findMany({
        where: { productId: resolved },
        select: { comment: true, rating: true },
        take: 100
      });

      const topicCounts = new Map<string, number>();
      for (const [topic, keywords] of Object.entries(REVIEW_TOPIC_KEYWORDS)) {
        let count = 0;
        for (const r of reviews) {
          const text = String(r.comment || '').toLowerCase();
          if (keywords.some((kw) => text.includes(kw.toLowerCase()))) count += 1;
        }
        if (count > 0) topicCounts.set(topic, count);
      }

      const topics = [...topicCounts.entries()]
        .map(([key, count]) => ({ key, count, label: key }))
        .sort((a, b) => b.count - a.count);

      const product = await findProductByPublicRef(resolved, { include: PRODUCT_INCLUDE });
      res.json({
        productId: product ? publicProductId(product) : productRef,
        reviewCount: reviews.length,
        topics: topics.length ? topics : [{ key: 'general', count: reviews.length, label: 'general' }]
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to aggregate review topics' });
    }
  }

  /** GET /api/rfqs/open */
  static async listOpenRfqs(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });

      const rfqs = await (prisma as any).rfq.findMany({
        where: { status: 'OPEN' },
        orderBy: { createdAt: 'desc' },
        take: 50,
        include: { quotes: { where: { sellerId }, take: 1 } }
      });

      res.json({
        rfqs: rfqs.map((r: any) => ({
          id: r.id,
          title: r.title,
          details: r.details,
          qty: r.qty,
          city: r.city,
          deadline: r.deadline,
          status: r.status,
          createdAt: r.createdAt,
          myQuote: r.quotes?.[0] || null
        }))
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list RFQs' });
    }
  }

  /** POST /api/rfqs/:id/quotes */
  static async createRfqQuote(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });
      const rfqId = String(req.params.id || '');
      const message = String(req.body?.message || '').trim() || null;
      const unitPriceIqd = req.body?.unitPriceIqd != null ? Number(req.body.unitPriceIqd) : null;

      const rfq = await (prisma as any).rfq.findFirst({ where: { id: rfqId, status: 'OPEN' } });
      if (!rfq) return res.status(404).json({ error: 'RFQ not found or closed' });

      const row = await (prisma as any).rfqQuote.create({
        data: {
          rfqId,
          sellerId,
          unitPriceIqd: Number.isFinite(unitPriceIqd as number) ? unitPriceIqd : null,
          message,
          status: 'PENDING'
        }
      });
      res.status(201).json({ quote: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to submit quote' });
    }
  }

  /** POST /api/storefront/sample-request */
  static async sampleRequest(req: Request, res: Response) {
    try {
      const productRef = String(req.body?.productId || '').trim();
      const qty = Math.max(1, Number(req.body?.qty) || 1);
      const city = String(req.body?.city || '').trim() || null;
      if (!productRef) return res.status(400).json({ error: 'productId required' });

      const product = await findProductByPublicRef(productRef, {
        where: { isAvailable: true, sampleAvailable: true },
        include: PRODUCT_INCLUDE
      });
      if (!product) return res.status(404).json({ error: 'Sample not available for this product' });
      const lcId = publicProductId(product);

      res.status(201).json({
        request: {
          id: `sample_${Date.now()}`,
          productId: lcId,
          sellerId: product.sellerId,
          qty,
          city,
          buyerId: (req as any).buyer?.id || null,
          status: 'PENDING',
          note: 'Sample order stub. Fulfillment workflow TBD'
        }
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to request sample' });
    }
  }

  /** GET /api/storefront/live-sessions */
  static async liveSessions(_req: Request, res: Response) {
    try {
      const now = new Date();
      const campaigns = await (prisma as any).dealCampaign
        .findMany({
          where: { isActive: true, startsAt: { lte: now }, endsAt: { gte: now } },
          orderBy: { startsAt: 'asc' },
          take: 20
        })
        .catch(() => []);

      const sessions = (campaigns as any[]).map((c) => ({
        id: c.id,
        type: 'LIVE',
        titleEn: c.titleEn,
        titleCkb: c.titleCkb,
        titleAr: c.titleAr,
        startsAt: c.startsAt,
        endsAt: c.endsAt,
        bannerUrl: c.bannerUrl,
        sellerId: c.sellerId,
        viewerCount: 0,
        stub: false
      }));

      if (!sessions.length) {
        return res.json({ sessions: [] });
      }

      res.json({ sessions });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load live sessions' });
    }
  }

  /** GET /api/storefront/refurbished/eligibility */
  static async refurbishedEligibility(_req: Request, res: Response) {
    res.json({
      program: 'Lani Refurbished',
      eligibleConditions: ['REFURBISHED'],
      rules: {
        inspectionRequired: true,
        warrantyDaysMin: 90,
        returnWindowDays: 14,
        grading: ['A', 'B', 'C'],
        prohibited: ['counterfeit', 'missing serial', 'water damage'],
        badge: 'lani_refurbished'
      },
      note: 'MVP eligibility rules stub'
    });
  }

  /** POST /api/storefront/shipping-quote */
  static async shippingQuote(req: Request, res: Response) {
    try {
      const sellerId = String(req.body?.sellerId || '').trim();
      const governorate = String(req.body?.governorate || '').trim();
      const cartTotal = Number(req.body?.cartTotal) || 0;
      const buyerId = String((req as any).buyer?.id || '').trim() || null;
      if (!sellerId || !governorate) {
        return res.status(400).json({ error: 'sellerId and governorate required' });
      }

      const { resolveShippingFee } = await import('../services/promotions.js');
      const quote = await resolveShippingFee({
        sellerId,
        governorate,
        cartTotalIqd: cartTotal,
        buyerId
      });

      const zone = await (prisma as any).shippingZone.findFirst({
        where: { sellerId, governorate: { equals: governorate, mode: 'insensitive' } }
      });

      res.json({
        sellerId,
        governorate,
        cartTotal,
        feeIqd: quote.feeIqd,
        freeShippingApplied: quote.freeShippingApplied,
        freeShippingThresholdIqd: quote.freeShippingThresholdIqd,
        plusWaived: quote.plusWaived,
        etaHoursMin: quote.etaHoursMin,
        etaHoursMax: quote.etaHoursMax,
        codAllowed: quote.codAllowed,
        zone: zone || null
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to quote shipping' });
    }
  }

  /** GET /api/storefront/orders/:id/tracking */
  static async trackingTimeline(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const order = await (prisma as any).order.findUnique({
        where: { id },
        select: { id: true, status: true, createdAt: true, updatedAt: true, governorate: true }
      });

      const baseTime = order?.createdAt ? new Date(order.createdAt) : new Date();
      const steps = [
        { key: 'PLACED', label: 'Order placed', at: baseTime.toISOString(), done: true },
        {
          key: 'CONFIRMED',
          label: 'Seller confirmed',
          at: new Date(baseTime.getTime() + 3600000).toISOString(),
          done: !!order
        },
        {
          key: 'SHIPPED',
          label: 'Out for delivery',
          at: new Date(baseTime.getTime() + 86400000).toISOString(),
          done: order && ['SHIPPED', 'DELIVERED', 'COMPLETED'].includes(String(order.status))
        },
        {
          key: 'DELIVERED',
          label: 'Delivered',
          at: new Date(baseTime.getTime() + 172800000).toISOString(),
          done: order && ['DELIVERED', 'COMPLETED'].includes(String(order.status))
        }
      ];

      res.json({
        orderId: id,
        status: order?.status || 'UNKNOWN',
        governorate: order?.governorate || null,
        steps,
        stub: true
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load tracking' });
    }
  }

  /** GET /api/storefront/loyalty/earn-preview */
  static async loyaltyEarnPreview(req: Request, res: Response) {
    try {
      const cartTotal = Number(req.query.cartTotal) || 0;
      const buyerId = (req as any).buyer?.id;
      let tier = 'BRONZE';
      if (buyerId) {
        const acct = await (prisma as any).loyaltyAccount.findUnique({ where: { buyerId } });
        if (acct) tier = acct.tier;
      }
      const rate = tier === 'GOLD' ? 0.02 : tier === 'SILVER' ? 0.015 : 0.01;
      const points = Math.floor(cartTotal * rate);
      res.json({ cartTotal, tier, earnRate: rate, pointsPreview: points, stub: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to preview loyalty' });
    }
  }

  /** GET/POST /api/storefront/referral */
  static async referralCode(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });

      if (req.method === 'POST') {
        const custom = String(req.body?.code || '').trim().toUpperCase().slice(0, 12);
        const code = custom || `LANI${buyerId.slice(0, 6).toUpperCase()}`;
        return res.json({ code, created: true, stub: true });
      }

      res.json({
        code: `LANI${buyerId.slice(0, 6).toUpperCase()}`,
        uses: 0,
        rewardPoints: 500,
        stub: true
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Referral failed' });
    }
  }

  /** POST /api/storefront/price-alerts */
  static async priceAlert(req: Request, res: Response) {
    try {
      const productRef = String(req.body?.productId || '').trim();
      const targetPrice = Number(req.body?.targetPrice);
      if (!productRef || !Number.isFinite(targetPrice) || targetPrice <= 0) {
        return res.status(400).json({ error: 'productId and targetPrice required' });
      }
      const product = await findProductByPublicRef(productRef, { include: PRODUCT_INCLUDE });
      if (!product) return res.status(404).json({ error: 'Product not found' });
      res.status(201).json({
        alert: {
          id: `alert_${Date.now()}`,
          productId: publicProductId(product),
          targetPrice,
          buyerId: (req as any).buyer?.id || null,
          status: 'ACTIVE',
          stub: true
        }
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to create price alert' });
    }
  }

  /** GET /api/marketplace/analytics/summary */
  static async sellerAnalyticsSummary(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });

      const [productCount, orderCount, revenueAgg, inquiryCount] = await Promise.all([
        (prisma as any).product.count({ where: { sellerId } }),
        (prisma as any).order.count({ where: { sellerId } }),
        (prisma as any).order.aggregate({
          where: { sellerId, status: { in: ['DELIVERED', 'COMPLETED'] } },
          _sum: { codAmountIqd: true }
        }).catch(() => ({ _sum: { codAmountIqd: 0 } })),
        (prisma as any).inquiry.count({ where: { sellerId } }).catch(() => 0)
      ]);

      res.json({
        sellerId,
        products: productCount,
        orders: orderCount,
        deliveredRevenueIqd: Number(revenueAgg?._sum?.codAmountIqd || 0),
        openInquiries: inquiryCount,
        period: 'all_time',
        stub: true
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load analytics' });
    }
  }

  /** GET /api/marketplace/bulk-import-template */
  static async bulkImportTemplate(_req: Request, res: Response) {
    const headers = [
      'nameEn',
      'nameCkb',
      'nameAr',
      'barcode',
      'category',
      'brand',
      'condition',
      'listPrice',
      'salePrice',
      'wholesaleMoq',
      'summary',
      'laniChoice',
      'sampleAvailable',
      'fastShipHours',
      'inTheBox',
      'warrantyText',
      'isAvailable'
    ];
    res.type('text/csv').send(`${headers.join(',')}\n`);
  }

  /** POST /api/storefront/ai-guided-sourcing */
  static async aiGuidedSourcing(req: Request, res: Response) {
    try {
      const need = String(req.body?.need || '').trim();
      const city = String(req.body?.city || '').trim() || null;
      const qty = req.body?.qty != null ? Number(req.body.qty) : null;
      if (!need) return res.status(400).json({ error: 'need required' });

      const tokens = need.split(/\s+/).filter((t) => t.length > 2).slice(0, 5);
      const or = tokens.flatMap((t) => [
        { nameEn: { contains: t, mode: 'insensitive' as const } },
        { category: { contains: t, mode: 'insensitive' as const } },
        { brand: { contains: t, mode: 'insensitive' as const } }
      ]);
      if (!or.length) or.push({ nameEn: { contains: need, mode: 'insensitive' as const } });

      const lane = requestDataLane(req as any);
      const products = await (prisma as any).product.findMany({
        where: { isAvailable: true, AND: [productLaneAnd(lane)], OR: or },
        include: PRODUCT_INCLUDE,
        take: 12,
        orderBy: { soldCount: 'desc' }
      });

      const categories = [...new Set(products.map((p: any) => p.category).filter(Boolean))];

      res.json({
        need,
        city,
        qty,
        suggestedCategories: categories.slice(0, 5),
        products: products.map(productMiniCard),
        mode: 'keyword_stub'
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Sourcing failed' });
    }
  }

  /** GET /api/storefront/vertical-pack */
  static async verticalPackMeta(req: Request, res: Response) {
    const vertical = String(req.query.vertical || 'grocery').toLowerCase();
    const packs: Record<string, object> = {
      grocery: {
        fields: ['expiryDate', 'halal', 'weightKg', 'storageTemp', 'originCountry'],
        required: ['expiryDate', 'weightKg']
      },
      fashion: {
        fields: ['sizeChart', 'material', 'careInstructions', 'gender', 'season'],
        required: ['sizeChart', 'material']
      },
      electronics: {
        fields: ['warrantyMonths', 'voltage', 'modelNumber', 'inTheBox', 'conditionGrade'],
        required: ['warrantyMonths', 'modelNumber']
      },
      auto: {
        fields: ['partNumber', 'vehicleFitment', 'oem', 'conditionGrade'],
        required: ['partNumber', 'vehicleFitment']
      },
      pharma: {
        fields: ['rxRequired', 'batchNumber', 'expiryDate', 'storageTemp'],
        required: ['expiryDate', 'rxRequired']
      },
      digital: {
        fields: ['licenseType', 'deliveryMethod', 'regionLock', 'activationSteps'],
        required: ['deliveryMethod']
      }
    };
    const schema = packs[vertical] || packs.grocery;
    res.json({ vertical, schema, stub: true });
  }

  /** GET /api/driver/shift-stub */
  static async driverShiftStub(_req: Request, res: Response) {
    res.status(404).json({ errorKey: 'err_not_available', error: 'Not available' });
  }

  /** GET /api/storefront/fintech-offers */
  static async fintechOffers(_req: Request, res: Response) {
    res.status(404).json({ errorKey: 'err_not_available', error: 'Not available' });
  }

  /** GET /api/storefront/creator-storefront */
  static async creatorStorefront(req: Request, res: Response) {
    try {
      const handle = String(req.query.handle || '').trim().toLowerCase();
      if (!handle) return res.status(400).json({ error: 'handle required' });

      res.json({
        handle,
        displayName: handle.replace(/-/g, ' '),
        bio: 'Creator storefront stub',
        curatedProductIds: [],
        followerCount: 0,
        stub: true
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to load creator storefront' });
    }
  }

  /** POST /api/storefront/wishlist/share */
  static async wishlistSocial(req: Request, res: Response) {
    try {
      const buyerId = (req as any).buyer?.id;
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const shareToken = `wl_${buyerId.slice(0, 8)}_${Date.now().toString(36)}`;
      res.json({
        shareUrl: `/wishlist/shared/${shareToken}`,
        token: shareToken,
        expiresInHours: 72,
        stub: true
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to share wishlist' });
    }
  }

  /** POST /api/products/questions/:id/answer */
  static async answerQuestion(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) return res.status(400).json({ error: 'Organization required' });
      const id = String(req.params.id || '');
      const answer = String(req.body?.answer || '').trim();
      if (!answer) return res.status(400).json({ error: 'answer required' });

      const row = await (prisma as any).productQuestion.updateMany({
        where: { id, sellerId },
        data: { answer, status: 'ANSWERED', updatedAt: new Date() }
      });
      if (!row.count) return res.status(404).json({ error: 'Question not found' });
      res.json({ ok: true });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to answer question' });
    }
  }

  /** POST /api/platform/marketplace/feature-flags */
  static async featureFlagsUpsert(req: Request, res: Response) {
    try {
      const key = String(req.body?.key || '').trim();
      if (!key) return res.status(400).json({ error: 'key required' });
      const enabled = req.body?.enabled !== false;
      const payload = req.body?.payload ?? null;

      const row = await (prisma as any).marketplaceFeatureFlag.upsert({
        where: { key },
        create: { key, enabled, payload },
        update: { enabled, payload, updatedAt: new Date() }
      });
      res.json({ flag: row });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to upsert feature flag' });
    }
  }

  /** GET /api/platform/marketplace/feature-flags */
  static async featureFlagsList(_req: Request, res: Response) {
    try {
      const rows = await (prisma as any).marketplaceFeatureFlag.findMany({
        orderBy: { key: 'asc' }
      });
      res.json({ status: 'ok', flags: rows });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Failed to list feature flags' });
    }
  }

  /** POST /api/storefront/compare */
  static async compareTray(req: Request, res: Response) {
    try {
      const productIds = Array.isArray(req.body?.productIds)
        ? req.body.productIds.map(String).filter(Boolean).slice(0, 4)
        : [];
      if (productIds.length < 2) {
        return res.status(400).json({ error: 'At least 2 productIds required' });
      }

      const lane = requestDataLane(req as any);
      const resolved = await resolveProductIds(productIds);
      const rows = resolved.length
        ? await (prisma as any).product.findMany({
            where: { id: { in: resolved }, isAvailable: true, AND: [productLaneAnd(lane)] },
            include: PRODUCT_INCLUDE
          })
        : [];

      const items = rows.map((p: any) => {
        const mini = productMiniCard(p);
        return {
          ...mini,
          summary: p.summary || null,
          warrantyText: p.warrantyText || null,
          inTheBox: p.inTheBox || null,
          fastShipHours: p.fastShipHours ?? null,
          keyAttributes: p.keyAttributes || null
        };
      });

      res.json({
        productIds: items.map((i: { id: string }) => i.id),
        items,
        fields: ['price', 'condition', 'brand', 'warrantyText', 'fastShipHours']
      });
    } catch (err: any) {
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Compare failed' });
    }
  }
}
