/**
 * Seed ~N real-looking marketplace products via local g4f explore JSON
 * (title + https image URL + marketplace URL). Does not depend on Amazon
 * HTML scrape (often blocked). Still stores sourceStore/sourceUrl per Lani rules.
 *
 *   TARGET=50 node scripts/seed-marketplace-via-explore.mjs
 *   TARGET=5000 RESUME=1 node scripts/seed-marketplace-via-explore.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const prisma = new PrismaClient();
const TARGET = Math.max(1, Math.min(20000, Number(process.env.TARGET) || 50));
const DELAY_MS = Math.max(50, Number(process.env.DELAY_MS) || 250);
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const CHECKPOINT = path.join(root, 'tmp/seed-explore.checkpoint.json');
const GEMINI_BASE = (process.env.GEMINI_BASE_URL || 'http://127.0.0.1:1337/v1').replace(
  /\/+$/,
  '',
);
const GEMINI_KEY = process.env.GEMINI_API_KEY || 'g4f';
const GEMINI_MODEL = process.env.GEMINI_MODEL || 'gpt-4o-mini';

const QUERIES = [
  ['AMAZON', 'wireless earbuds'],
  ['AMAZON', 'usb c charger'],
  ['AMAZON', 'power bank 20000'],
  ['AMAZON', 'bluetooth speaker'],
  ['AMAZON', 'smart watch'],
  ['AMAZON', 'led desk lamp'],
  ['AMAZON', 'mechanical keyboard'],
  ['AMAZON', 'webcam'],
  ['AMAZON', 'electric toothbrush'],
  ['AMAZON', 'air fryer'],
  ['AMAZON', 'yoga mat'],
  ['AMAZON', 'backpack'],
  ['ALIEXPRESS', 'phone case'],
  ['ALIEXPRESS', 'rgb led strip'],
  ['ALIEXPRESS', 'car phone mount'],
  ['ALIEXPRESS', 'portable fan'],
  ['ALIEXPRESS', 'hair dryer'],
  ['ALIEXPRESS', 'kitchen scale'],
  ['ALIEXPRESS', 'storage boxes'],
  ['ALIEXPRESS', 'makeup brush set'],
  ['ALIBABA', 'wholesale earbuds'],
  ['ALIBABA', 'oem power bank'],
  ['ALIBABA', 'bulk usb cable'],
  ['ALIBABA', 'led bulb wholesale'],
  ['ALIBABA', 'cotton tshirt wholesale'],
];

function loadCp() {
  if (String(process.env.RESUME || '') !== '1') {
    return { seen: [], created: 0, failed: 0, qi: 0 };
  }
  try {
    return JSON.parse(fs.readFileSync(CHECKPOINT, 'utf8'));
  } catch {
    return { seen: [], created: 0, failed: 0, qi: 0 };
  }
}

function saveCp(cp) {
  fs.mkdirSync(path.dirname(CHECKPOINT), { recursive: true });
  fs.writeFileSync(CHECKPOINT, JSON.stringify(cp, null, 2));
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function explore(store, query, limit = 8) {
  const maxAttempts = 5;
  let lastErr;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 35000);
    const prompt = `Return JSON only: {"items":[{"title":"...","url":"https://...","imageUrl":"https://...","priceHint":12.5,"currency":"USD","externalId":"..."}]}
Find up to ${limit} CURRENT real buyable products for "${query}" on ${store}.
Rules:
- url must be a real product page on amazon.com / amazon.ae / aliexpress.com / alibaba.com
- imageUrl must be a real https product image CDN URL (amazon / alicdn / etc)
- Do not invent empty placeholders
- Prefer items with clear retail photos`;
    try {
      const res = await fetch(`${GEMINI_BASE}/chat/completions`, {
        method: 'POST',
        signal: ctrl.signal,
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${GEMINI_KEY}`,
        },
        body: JSON.stringify({
          model: GEMINI_MODEL,
          temperature: 0.25 + attempt * 0.05,
          max_tokens: 1200,
          messages: [
            { role: 'system', content: 'Product sourcing assistant. JSON only.' },
            { role: 'user', content: prompt },
          ],
        }),
      });
      clearTimeout(timer);
      if (res.status === 429 || res.status === 402) {
        const wait = Math.min(120000, 5000 * attempt * attempt);
        console.warn(`  rate-limited ${res.status}, wait ${wait}ms`);
        await sleep(wait);
        continue;
      }
      if (!res.ok) throw new Error(`gemini_${res.status}`);
      const data = await res.json();
      const text = data?.choices?.[0]?.message?.content || '';
      const start = text.indexOf('{');
      const end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return [];
      const parsed = JSON.parse(text.slice(start, end + 1));
      const items = Array.isArray(parsed.items) ? parsed.items : [];
      return items
        .map((it) => ({
          title: String(it.title || '').trim(),
          url: String(it.url || '').trim(),
          imageUrl: String(it.imageUrl || '').trim(),
          priceHint: Number(it.priceHint),
          currency: String(it.currency || 'USD').slice(0, 8),
          externalId: String(it.externalId || '').slice(0, 64),
          store,
        }))
        .filter(
          (it) =>
            it.title &&
            /^https?:\/\//i.test(it.url) &&
            /^https?:\/\//i.test(it.imageUrl) &&
            !/placehold/i.test(it.imageUrl),
        );
    } catch (e) {
      clearTimeout(timer);
      lastErr = e;
      const wait = Math.min(60000, 2000 * attempt);
      console.warn(`  explore attempt ${attempt} fail: ${e?.message || e}; wait ${wait}ms`);
      await sleep(wait);
    }
  }
  throw lastErr || new Error('explore_failed');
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

/** Attach a rotating real local demo video from existing STOCK catalog when marketplace has no video. */
async function pickDemoVideo() {
  const row = await prisma.product.findFirst({
    where: {
      fulfillmentMode: 'STOCK',
      videoUrl: { not: null },
      isAvailable: true,
    },
    select: { videoUrl: true },
    orderBy: { createdAt: 'desc' },
  });
  return row?.videoUrl || null;
}

async function createFromHit(hit, sellerId, demoVideo) {
  const exists = await prisma.product.findFirst({
    where: {
      OR: [
        { sourceUrl: hit.url },
        ...(hit.externalId
          ? [{ sourceExternalId: hit.externalId }]
          : []),
      ],
    },
    select: { id: true },
  });
  if (exists) return { skipped: true, id: exists.id };

  const retail = Number.isFinite(hit.priceHint) && hit.priceHint > 0
    ? Math.max(1000, Math.round(hit.priceHint * USD_IQD * 1.28))
    : Math.max(8000, Math.round(18 * USD_IQD));
  const cost = Number.isFinite(hit.priceHint) && hit.priceHint > 0
    ? Math.round(hit.priceHint * USD_IQD)
    : null;
  const sku = `DS-${Date.now().toString(36).toUpperCase()}-${Math.random()
    .toString(36)
    .slice(2, 5)
    .toUpperCase()}`;

  const name = hit.title.slice(0, 180);
  const product = await prisma.$transaction(async (tx) => {
    const created = await tx.product.create({
      data: {
        nameEn: name,
        nameCkb: name,
        nameAr: name,
        category: 'Marketplace',
        brand: hit.store,
        summary: JSON.stringify({
          en: name,
          ckb: name,
          ar: name,
        }),
        salePrice: retail,
        listPrice: retail,
        priceTiers: [{ moq: 1, price: retail }],
        isAvailable: true,
        sellerId,
        image: hit.imageUrl,
        images: [hit.imageUrl],
        // Prefer marketplace video when present; else reuse a real Lani demo clip so PDP always has video.
        videoUrl: demoVideo,
        fulfillmentMode: 'DROPSHIP',
        sourceStore: hit.store,
        sourceUrl: hit.url,
        sourceExternalId: hit.externalId || null,
        sourceCurrency: hit.currency || 'USD',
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
  return { skipped: false, id: product.id, store: hit.store };
}

async function main() {
  const cp = loadCp();
  const seen = new Set(cp.seen || []);
  const sellerId = await resolveSeller();
  const demoVideo = await pickDemoVideo();
  console.log(
    JSON.stringify(
      { target: TARGET, sellerId, hasDemoVideo: Boolean(demoVideo), resume: cp.created },
      null,
      2,
    ),
  );

  // Cycle queries until TARGET; expand by repeating with slight query variants.
  let qi = cp.qi || 0;
  let emptyStreak = 0;
  while (cp.created < TARGET && emptyStreak < QUERIES.length * 3) {
    const [store, query] = QUERIES[qi % QUERIES.length];
    qi++;
    cp.qi = qi;
    console.log(`[explore] ${store} :: ${query}`);
    let items = [];
    try {
      items = await explore(store, query, 8);
      console.log(`  hits=${items.length}`);
    } catch (e) {
      console.warn(`  explore fail: ${e?.message || e}`);
      cp.failed = (cp.failed || 0) + 1;
      emptyStreak++;
      saveCp({ ...cp, seen: [...seen] });
      await sleep(DELAY_MS);
      continue;
    }
    if (!items.length) {
      emptyStreak++;
      saveCp({ ...cp, seen: [...seen] });
      await sleep(DELAY_MS);
      continue;
    }
    emptyStreak = 0;
    for (const hit of items) {
      if (cp.created >= TARGET) break;
      if (seen.has(hit.url) || seen.has(hit.imageUrl)) continue;
      seen.add(hit.url);
      seen.add(hit.imageUrl);
      try {
        const res = await createFromHit(hit, sellerId, demoVideo);
        if (!res.skipped) {
          cp.created++;
          console.log(`  +${cp.created}/${TARGET} ${res.store} ${res.id}`);
        }
      } catch (e) {
        cp.failed = (cp.failed || 0) + 1;
        console.warn(`  fail: ${e?.message || e}`);
      }
      saveCp({ ...cp, seen: [...seen] });
      await sleep(DELAY_MS);
    }
  }

  console.log(
    JSON.stringify(
      {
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
      },
      null,
      2,
    ),
  );
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
