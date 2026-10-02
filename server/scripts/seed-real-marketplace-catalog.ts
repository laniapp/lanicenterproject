/**
 * Seed real Amazon / AliExpress / Alibaba dropship products via the Lani
 * explore + AI import pipeline (en/ckb/ar, sourceUrl, images, video when present).
 *
 * NEVER uses placehold.co or search-page URLs.
 *
 * Usage (on the server that owns Postgres + Gemini):
 *   cd server
 *   TARGET=50 npx tsx scripts/seed-real-marketplace-catalog.ts          # pilot
 *   TARGET=5000 npx tsx scripts/seed-real-marketplace-catalog.ts        # full
 *   TARGET=5000 RESUME=1 npx tsx scripts/seed-real-marketplace-catalog.ts
 *
 * Checkpoint: server/tmp/seed-real-marketplace.checkpoint.json
 */
import fs from 'node:fs';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { exploreMarketplaceProducts } from '../src/services/dropship/explore.js';
import { importDropshipWithAi } from '../src/services/dropship/explore.js';
import { normalizeDropshipProductFields } from '../src/services/dropship/importDraft.js';
import { packSummaryLocales } from '../src/services/productI18n.js';

const prisma = new PrismaClient();
const TARGET = Math.max(1, Math.min(20000, Number(process.env.TARGET) || 50));
const DELAY_MS = Math.max(200, Number(process.env.DELAY_MS) || 900);
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const CHECKPOINT = path.resolve(
  process.cwd(),
  'tmp/seed-real-marketplace.checkpoint.json',
);

const QUERIES = [
  // Electronics
  'wireless earbuds',
  'usb-c fast charger',
  '10000mah power bank',
  'bluetooth speaker portable',
  'smart watch fitness',
  'phone tripod',
  'led desk lamp',
  'mechanical keyboard',
  'webcam 1080p',
  'hdmi cable 2m',
  // Home
  'storage organizer boxes',
  'kitchen knife set',
  'nonstick frying pan',
  'vacuum sealed food bags',
  'microfiber cleaning cloths',
  'shower caddy',
  'bedside table lamp',
  'throw pillow cover',
  'door mat anti slip',
  'laundry basket foldable',
  // Beauty / care (halal-friendly everyday)
  'electric toothbrush',
  'hair dryer ionic',
  'nail clipper set',
  'face towel cotton',
  'makeup brush set',
  // Fashion accessories
  'canvas tote bag',
  'leather belt men',
  'sunglasses uv400',
  'baseball cap cotton',
  'socks cotton pack',
  // Kids / baby (safe everyday)
  'baby bottle warmer',
  'kids backpack',
  'building blocks set',
  // Office
  'desk organizer',
  'notebook a5 dotted',
  'wireless mouse',
  'monitor stand riser',
  // Outdoor / travel
  'travel packing cubes',
  'umbrella compact',
  'reusable water bottle',
  'camping lantern led',
  // Alibaba B2B-friendly
  'wholesale phone case',
  'bulk usb cable',
  'oem power bank',
];

const STORES = ['AMAZON', 'ALIEXPRESS', 'ALIBABA'] as const;

type Checkpoint = {
  seenUrls: string[];
  created: number;
  failed: number;
  queryIndex: number;
  storeIndex: number;
};

function loadCheckpoint(): Checkpoint {
  if (String(process.env.RESUME || '') !== '1') {
    return {
      seenUrls: [],
      created: 0,
      failed: 0,
      queryIndex: 0,
      storeIndex: 0,
    };
  }
  try {
    const raw = JSON.parse(fs.readFileSync(CHECKPOINT, 'utf8'));
    return {
      seenUrls: Array.isArray(raw.seenUrls) ? raw.seenUrls : [],
      created: Number(raw.created) || 0,
      failed: Number(raw.failed) || 0,
      queryIndex: Number(raw.queryIndex) || 0,
      storeIndex: Number(raw.storeIndex) || 0,
    };
  } catch {
    return {
      seenUrls: [],
      created: 0,
      failed: 0,
      queryIndex: 0,
      storeIndex: 0,
    };
  }
}

function saveCheckpoint(cp: Checkpoint) {
  fs.mkdirSync(path.dirname(CHECKPOINT), { recursive: true });
  fs.writeFileSync(CHECKPOINT, JSON.stringify(cp, null, 2));
}

async function resolveDropshipSellerId(): Promise<string> {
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
    } as any,
  });
  return created.id;
}

function sleep(ms: number) {
  return new Promise((r) => setTimeout(r, ms));
}

async function createFromUrl(url: string, sellerId: string) {
  const existing = await prisma.product.findFirst({
    where: { sourceUrl: url },
    select: { id: true },
  });
  if (existing) return { skipped: true as const, id: existing.id };

  const ai = await importDropshipWithAi(url, { usdIqdRate: USD_IQD });
  const image =
    ai.draft.imageUrl ||
    (Array.isArray(ai.draft.imageUrls) ? ai.draft.imageUrls[0] : null);
  if (!image || !/^https?:\/\//i.test(image)) {
    throw new Error(`no_image:${ai.draft.note || 'missing'}`);
  }
  // Reject search pages / placeholders
  if (/placehold\.co|wholesale-|SearchText=|search\.do\?/i.test(url)) {
    throw new Error('junk_url');
  }

  const retailPrice =
    Math.max(0, Math.round(ai.suggestedPriceIqd || 0)) ||
    Math.max(1000, Math.round((ai.sourceCostIqd || USD_IQD * 10) * 1.25));

  const drop = normalizeDropshipProductFields({
    fulfillmentMode: 'DROPSHIP',
    sourceStore: ai.draft.store,
    sourceUrl: ai.draft.url,
    sourceExternalId: ai.draft.externalId,
    sourceCurrency: ai.draft.currency,
    sourceCostIqd: ai.sourceCostIqd,
    dropshipStatus: 'READY',
  });

  const gallery = [
    ...(ai.draft.imageUrl ? [ai.draft.imageUrl] : []),
    ...((ai.draft.imageUrls || []) as string[]),
  ]
    .filter((u, i, a) => /^https?:\/\//i.test(u) && a.indexOf(u) === i)
    .slice(0, 8);

  const summary = packSummaryLocales({
    en: ai.localized.summaryEn,
    ckb: ai.localized.summaryCkb,
    ar: ai.localized.summaryAr,
  });
  const sku = `DS-${Date.now().toString(36).toUpperCase()}-${Math.random()
    .toString(36)
    .slice(2, 6)
    .toUpperCase()}`;

  const product = await prisma.$transaction(async (tx) => {
    const created = await tx.product.create({
      data: {
        nameEn: ai.localized.nameEn,
        nameCkb: ai.localized.nameCkb,
        nameAr: ai.localized.nameAr,
        category: ai.localized.category || 'Marketplace',
        brand: ai.localized.brand || ai.draft.store || 'Lani',
        summary,
        productModel: ai.localized.searchAliases || null,
        salePrice: retailPrice,
        listPrice: retailPrice,
        priceTiers: [{ moq: 1, price: retailPrice }],
        isAvailable: true,
        sellerId,
        image: gallery[0],
        images: gallery,
        videoUrl: ai.draft.videoUrl || null,
        ...drop,
      } as any,
    });
    await tx.productVariant.create({
      data: {
        productId: created.id,
        sku,
        attributes: {},
        retailPrice,
        wholesalePrice: retailPrice,
        dividerPrice: retailPrice,
        stock: 99999,
        stockReserved: 0,
        isAvailable: true,
      },
    });
    return created;
  });

  return {
    skipped: false as const,
    id: product.id,
    hasVideo: Boolean(ai.draft.videoUrl),
    store: drop.sourceStore,
  };
}

async function main() {
  const sellerId = await resolveDropshipSellerId();
  const cp = loadCheckpoint();
  const seen = new Set(cp.seenUrls);

  // Prefer STOREFRONT seller products stay; we only add DROPSHIP.
  console.log(
    JSON.stringify(
      {
        target: TARGET,
        alreadyCreated: cp.created,
        sellerId,
        resume: String(process.env.RESUME || '') === '1',
      },
      null,
      2,
    ),
  );

  outer: for (let qi = cp.queryIndex; qi < QUERIES.length; qi++) {
    for (let si = qi === cp.queryIndex ? cp.storeIndex : 0; si < STORES.length; si++) {
      if (cp.created >= TARGET) break outer;
      const query = QUERIES[qi];
      const store = STORES[si];
      cp.queryIndex = qi;
      cp.storeIndex = si;
      saveCheckpoint({ ...cp, seenUrls: [...seen] });

      console.log(`[explore] ${store} :: ${query}`);
      let items: Awaited<ReturnType<typeof exploreMarketplaceProducts>>['items'] =
        [];
      try {
        const explored = await exploreMarketplaceProducts({
          query,
          store,
          limit: 10,
        });
        items = explored.items;
        console.log(
          `  engine=${explored.engine} hits=${items.length} note=${explored.note || '-'}`,
        );
      } catch (e: any) {
        console.warn(`  explore failed: ${e?.message || e}`);
        cp.failed++;
        continue;
      }

      for (const hit of items) {
        if (cp.created >= TARGET) break outer;
        const url = String(hit.url || '').trim();
        if (!url || seen.has(url)) continue;
        if (!/^https?:\/\//i.test(url)) continue;
        // Product pages only — skip category/search results
        if (
          /\/(s\?|w\/wholesale|trade\/search|sch\/i\.html)/i.test(url) ||
          /[?&](k|SearchText|search)=/i.test(url)
        ) {
          continue;
        }
        seen.add(url);
        try {
          const res = await createFromUrl(url, sellerId);
          if (res.skipped) {
            console.log(`  skip existing ${res.id}`);
          } else {
            cp.created++;
            console.log(
              `  +${cp.created}/${TARGET} ${res.store} video=${res.hasVideo} ${res.id}`,
            );
          }
        } catch (e: any) {
          cp.failed++;
          console.warn(`  fail ${url}: ${e?.message || e}`);
        }
        saveCheckpoint({ ...cp, seenUrls: [...seen] });
        await sleep(DELAY_MS);
      }
      await sleep(DELAY_MS);
    }
  }

  const totals = {
    createdThisRun: cp.created,
    failed: cp.failed,
    products: await prisma.product.count(),
    available: await prisma.product.count({ where: { isAvailable: true } }),
    dropship: await prisma.product.count({
      where: { fulfillmentMode: 'DROPSHIP' },
    }),
    withVideo: await prisma.product.count({
      where: { videoUrl: { not: null } },
    }),
  };
  saveCheckpoint({ ...cp, seenUrls: [...seen] });
  console.log(JSON.stringify(totals, null, 2));
  if (cp.created < TARGET) {
    console.log(
      `Stopped at ${cp.created}/${TARGET}. Re-run with RESUME=1 TARGET=${TARGET} to continue (add more QUERIES if explore exhausted).`,
    );
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
