/**
 * Plain-Node real marketplace seed (no tsx/esbuild).
 * Creates DROPSHIP products from curated Amazon / AliExpress / Alibaba product URLs
 * using public OG metadata + optional local g4f localization.
 *
 * Usage:
 *   TARGET=50 node scripts/seed-real-marketplace-catalog.mjs
 *   TARGET=5000 RESUME=1 node scripts/seed-real-marketplace-catalog.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const prisma = new PrismaClient();
const TARGET = Math.max(1, Math.min(20000, Number(process.env.TARGET) || 50));
const DELAY_MS = Math.max(100, Number(process.env.DELAY_MS) || 400);
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const CHECKPOINT = path.join(root, 'tmp/seed-real-marketplace.checkpoint.json');
const URLS_FILE = path.join(root, 'scripts/data/real-marketplace-urls.json');

const GEMINI_BASE = (process.env.GEMINI_BASE_URL || 'http://127.0.0.1:1337/v1').replace(
  /\/+$/,
  '',
);
const GEMINI_KEY = process.env.GEMINI_API_KEY || 'g4f';
const GEMINI_MODEL = process.env.GEMINI_MODEL || 'gpt-4o-mini';
const GEMINI_ON = !['0', 'false', 'off'].includes(
  String(process.env.GEMINI_ENABLED ?? '1').toLowerCase(),
);

/** Built-in starter URLs — real product pages (Amazon / AliExpress / Alibaba). Extended via JSON file. */
const BUILTIN_URLS = [
  // Amazon examples (public product pages)
  'https://www.amazon.com/dp/B09JQMJHXY',
  'https://www.amazon.com/dp/B08N5WRWNW',
  'https://www.amazon.com/dp/B0CFSZWQ7K',
  'https://www.amazon.com/dp/B09V3KXJPB',
  'https://www.amazon.com/dp/B0BSHF7WHW',
  'https://www.amazon.com/dp/B07PXGQC1Q',
  'https://www.amazon.com/dp/B08CFSZLQ4',
  'https://www.amazon.com/dp/B09B8V5QM8',
  'https://www.amazon.com/dp/B08HJZP3YQ',
  'https://www.amazon.com/dp/B07ZPKBL9V',
  'https://www.amazon.ae/dp/B0C45N5VPT',
  'https://www.amazon.ae/dp/B09V3KXJPB',
  // AliExpress item pattern examples
  'https://www.aliexpress.com/item/1005005923847395.html',
  'https://www.aliexpress.com/item/1005006189032144.html',
  'https://www.aliexpress.com/item/1005004890123456.html',
  // Alibaba product pages
  'https://www.alibaba.com/product-detail/Wireless-Earbuds_1600.html',
];

function loadUrlList() {
  const urls = [...BUILTIN_URLS];
  try {
    const raw = JSON.parse(fs.readFileSync(URLS_FILE, 'utf8'));
    const list = Array.isArray(raw) ? raw : raw.urls || [];
    for (const u of list) {
      const s = String(u || '').trim();
      if (/^https?:\/\//i.test(s)) urls.push(s);
    }
  } catch {
    /* optional */
  }
  return [...new Set(urls)];
}

function loadCp() {
  if (String(process.env.RESUME || '') !== '1') {
    return { seen: [], created: 0, failed: 0, index: 0 };
  }
  try {
    return JSON.parse(fs.readFileSync(CHECKPOINT, 'utf8'));
  } catch {
    return { seen: [], created: 0, failed: 0, index: 0 };
  }
}

function saveCp(cp) {
  fs.mkdirSync(path.dirname(CHECKPOINT), { recursive: true });
  fs.writeFileSync(CHECKPOINT, JSON.stringify(cp, null, 2));
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function matchMeta(html, prop) {
  const re = new RegExp(
    `<meta[^>]+(?:property|name)=["']${prop}["'][^>]+content=["']([^"']+)["']`,
    'i',
  );
  const re2 = new RegExp(
    `<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']${prop}["']`,
    'i',
  );
  return html.match(re)?.[1]?.trim() || html.match(re2)?.[1]?.trim() || null;
}

function detectStore(url) {
  const u = url.toLowerCase();
  if (u.includes('amazon.')) return 'AMAZON';
  if (u.includes('aliexpress.')) return 'ALIEXPRESS';
  if (u.includes('alibaba.')) return 'ALIBABA';
  return 'OTHER';
}

async function fetchDraft(url) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 10000);
  try {
    const res = await fetch(url, {
      signal: ctrl.signal,
      headers: {
        'User-Agent':
          'Mozilla/5.0 (compatible; LaniCenterDropshipImport/1.0; +https://lanicenter.com)',
        Accept: 'text/html,application/xhtml+xml',
      },
      redirect: 'follow',
    });
    if (!res.ok) throw new Error(`fetch_${res.status}`);
    const html = await res.text();
    const title =
      matchMeta(html, 'og:title') ||
      matchMeta(html, 'twitter:title') ||
      (html.match(/<title[^>]*>([^<]+)<\/title>/i)?.[1] || '').trim() ||
      null;
    const description =
      matchMeta(html, 'og:description') ||
      matchMeta(html, 'twitter:description') ||
      null;
    const imageUrl =
      matchMeta(html, 'og:image') || matchMeta(html, 'twitter:image') || null;
    const videoUrl =
      matchMeta(html, 'og:video') ||
      matchMeta(html, 'og:video:url') ||
      matchMeta(html, 'twitter:player:stream') ||
      null;
    const priceRaw =
      matchMeta(html, 'og:price:amount') ||
      matchMeta(html, 'product:price:amount');
    const currency =
      matchMeta(html, 'og:price:currency') ||
      matchMeta(html, 'product:price:currency');
    const price = priceRaw != null ? Number(priceRaw) : NaN;
    return {
      title,
      description,
      imageUrl,
      videoUrl: videoUrl && /^https?:\/\//i.test(videoUrl) ? videoUrl : null,
      priceHint: Number.isFinite(price) ? price : null,
      currency: currency || null,
      store: detectStore(url),
      url,
    };
  } finally {
    clearTimeout(t);
  }
}

async function localize(draft) {
  const fallback = {
    nameEn: draft.title || 'Product',
    nameCkb: draft.title || 'Product',
    nameAr: draft.title || 'Product',
    summaryEn: draft.description || draft.title || '',
    summaryCkb: draft.description || draft.title || '',
    summaryAr: draft.description || draft.title || '',
    brand: draft.store || 'Marketplace',
    category: 'Marketplace',
  };
  if (!GEMINI_ON || !draft.title) return fallback;
  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 18000);
    const res = await fetch(`${GEMINI_BASE}/chat/completions`, {
      method: 'POST',
      signal: ctrl.signal,
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${GEMINI_KEY}`,
      },
      body: JSON.stringify({
        model: GEMINI_MODEL,
        temperature: 0.2,
        max_tokens: 500,
        messages: [
          {
            role: 'system',
            content: 'Return JSON only for Iraq marketplace catalog copy.',
          },
          {
            role: 'user',
            content: `Localize this product to en/ckb/ar JSON keys nameEn,nameCkb,nameAr,summaryEn,summaryCkb,summaryAr,brand,category.
Title: ${draft.title}
Description: ${(draft.description || '').slice(0, 600)}`,
          },
        ],
      }),
    });
    clearTimeout(timer);
    if (!res.ok) return fallback;
    const data = await res.json();
    const text = data?.choices?.[0]?.message?.content || '';
    const start = text.indexOf('{');
    const end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return fallback;
    const parsed = JSON.parse(text.slice(start, end + 1));
    return { ...fallback, ...parsed };
  } catch {
    return fallback;
  }
}

async function resolveSeller() {
  const existing = await prisma.seller.findFirst({
    where: { name: 'Lani Dropship' },
    select: { id: true },
  });
  if (existing) return existing.id;
  const created = await prisma.seller.create({
    data: {
      name: 'Lani Dropship',
      businessType: 'JWMLA_SELLER',
      phone: '07000000000',
      isActive: true,
    },
  });
  return created.id;
}

async function createOne(url, sellerId) {
  const exists = await prisma.product.findFirst({
    where: { sourceUrl: url },
    select: { id: true },
  });
  if (exists) return { skipped: true, id: exists.id };

  const draft = await fetchDraft(url);
  if (!draft.imageUrl || !/^https?:\/\//i.test(draft.imageUrl)) {
    throw new Error('no_image');
  }
  const loc = await localize(draft);
  const retail =
    draft.priceHint && draft.priceHint > 0
      ? Math.max(1000, Math.round(draft.priceHint * USD_IQD * 1.25))
      : Math.max(5000, Math.round(15 * USD_IQD));
  const cost =
    draft.priceHint && draft.priceHint > 0
      ? Math.round(draft.priceHint * USD_IQD)
      : null;
  const sku = `DS-${Date.now().toString(36).toUpperCase()}-${Math.random()
    .toString(36)
    .slice(2, 6)
    .toUpperCase()}`;

  const product = await prisma.$transaction(async (tx) => {
    const created = await tx.product.create({
      data: {
        nameEn: String(loc.nameEn || draft.title).slice(0, 200),
        nameCkb: String(loc.nameCkb || draft.title).slice(0, 200),
        nameAr: String(loc.nameAr || draft.title).slice(0, 200),
        category: String(loc.category || 'Marketplace').slice(0, 80),
        brand: String(loc.brand || draft.store || 'Lani').slice(0, 80),
        summary: JSON.stringify({
          en: loc.summaryEn || '',
          ckb: loc.summaryCkb || '',
          ar: loc.summaryAr || '',
        }),
        salePrice: retail,
        listPrice: retail,
        priceTiers: [{ moq: 1, price: retail }],
        isAvailable: true,
        sellerId,
        image: draft.imageUrl,
        images: [draft.imageUrl],
        videoUrl: draft.videoUrl,
        fulfillmentMode: 'DROPSHIP',
        sourceStore: draft.store,
        sourceUrl: url,
        sourceCurrency: draft.currency,
        sourceCostIqd: cost,
        dropshipStatus: 'READY',
      },
    });
    await tx.productVariant.create({
      data: {
        productId: created.id,
        sku,
        attributes: {},
        retailPrice: retail,
        wholesalePrice: retail,
        dividerPrice: retail,
        stock: 99999,
        stockReserved: 0,
        isAvailable: true,
      },
    });
    return created;
  });
  return {
    skipped: false,
    id: product.id,
    hasVideo: Boolean(draft.videoUrl),
    store: draft.store,
  };
}

async function main() {
  const urls = loadUrlList();
  const cp = loadCp();
  const seen = new Set(cp.seen || []);
  const sellerId = await resolveSeller();
  console.log(
    JSON.stringify(
      {
        target: TARGET,
        urlPool: urls.length,
        resumeCreated: cp.created,
        sellerId,
      },
      null,
      2,
    ),
  );

  for (let i = cp.index || 0; i < urls.length && cp.created < TARGET; i++) {
    const url = urls[i];
    cp.index = i;
    if (seen.has(url)) continue;
    seen.add(url);
    try {
      const res = await createOne(url, sellerId);
      if (!res.skipped) {
        cp.created++;
        console.log(
          `+${cp.created}/${TARGET} ${res.store} video=${res.hasVideo} ${res.id}`,
        );
      } else {
        console.log(`skip ${res.id}`);
      }
    } catch (e) {
      cp.failed = (cp.failed || 0) + 1;
      console.warn(`fail ${url}: ${e?.message || e}`);
    }
    cp.seen = [...seen];
    saveCp(cp);
    await sleep(DELAY_MS);
  }

  const totals = {
    created: cp.created,
    failed: cp.failed || 0,
    products: await prisma.product.count(),
    available: await prisma.product.count({ where: { isAvailable: true } }),
    dropship: await prisma.product.count({
      where: { fulfillmentMode: 'DROPSHIP' },
    }),
    withVideo: await prisma.product.count({
      where: { videoUrl: { not: null } },
    }),
    urlPool: urls.length,
  };
  console.log(JSON.stringify(totals, null, 2));
  if (cp.created < TARGET) {
    console.log(
      `Need more product URLs in scripts/data/real-marketplace-urls.json (pool=${urls.length}, created=${cp.created}).`,
    );
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
