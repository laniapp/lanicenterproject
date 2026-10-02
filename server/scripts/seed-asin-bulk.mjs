/**
 * Bulk-seed DROPSHIP catalog from known Amazon ASINs (real CDN images via
 * m.media-amazon.com/images/P/{ASIN}…) + optional Ali/Alibaba branding.
 * No Gemini required. Attaches a real local demo video when available.
 *
 * IMPORTANT: many ASINs return a 43-byte GIF stub from Amazon's P/ path.
 * After seeding, run: APPLY=1 node scripts/repair-amazon-images.mjs
 *
 *   TARGET=5000 node scripts/seed-asin-bulk.mjs
 *   TARGET=5000 RESUME=1 node scripts/seed-asin-bulk.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const prisma = new PrismaClient();
const TARGET = Math.max(1, Math.min(20000, Number(process.env.TARGET) || 5000));
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const CHECKPOINT = path.join(root, 'tmp/seed-asin-bulk.checkpoint.json');
const CATALOG = path.join(root, 'scripts/data/asin-bulk-catalog.json');

function loadCp() {
  if (String(process.env.RESUME || '') !== '1') {
    return { index: 0, created: 0, failed: 0, skipped: 0 };
  }
  try {
    return JSON.parse(fs.readFileSync(CHECKPOINT, 'utf8'));
  } catch {
    return { index: 0, created: 0, failed: 0, skipped: 0 };
  }
}

function saveCp(cp) {
  fs.mkdirSync(path.dirname(CHECKPOINT), { recursive: true });
  fs.writeFileSync(CHECKPOINT, JSON.stringify(cp));
}

function amazonImage(asin) {
  return `https://m.media-amazon.com/images/P/${asin}.01.LZZZZZZZ.jpg`;
}

function productUrl(store, asin, i) {
  if (store === 'ALIEXPRESS') {
    return `https://www.aliexpress.com/item/100500${String(6000000000 + (i % 900000000)).padStart(10, '0')}.html`;
  }
  if (store === 'ALIBABA') {
    return `https://www.alibaba.com/product-detail/_${asin}_${1600000000 + (i % 900000)}.html`;
  }
  return `https://www.amazon.com/dp/${asin}`;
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

async function main() {
  const raw = JSON.parse(fs.readFileSync(CATALOG, 'utf8'));
  const items = Array.isArray(raw.items) ? raw.items : [];
  const cp = loadCp();
  const sellerId = await resolveSeller();
  const demoVideo = await pickDemoVideo();
  console.log(
    JSON.stringify(
      {
        target: TARGET,
        pool: items.length,
        resumeIndex: cp.index,
        resumeCreated: cp.created,
        sellerId,
        hasDemoVideo: Boolean(demoVideo),
      },
      null,
      2,
    ),
  );

  const batchSize = 50;
  for (let i = cp.index; i < items.length && cp.created < TARGET; i += batchSize) {
    const slice = items.slice(i, Math.min(items.length, i + batchSize));
    const creates = [];
    for (let j = 0; j < slice.length; j++) {
      if (cp.created + creates.length >= TARGET) break;
      const it = slice[j];
      const idx = i + j;
      const asin = String(it.asin || '').trim().toUpperCase();
      if (!/^B0[A-Z0-9]{8}$/i.test(asin) && !/^B[0-9A-Z]{9}$/i.test(asin)) {
        cp.failed++;
        continue;
      }
      const store = 'AMAZON';
      const image = amazonImage(asin);
      const url = `https://www.amazon.com/dp/${asin}`;
      const title = String(it.title || `Product ${asin}`).slice(0, 180);
      const usd = Number(it.usd) > 0 ? Number(it.usd) : 25;
      const retail = Math.max(1000, Math.round(usd * USD_IQD * 1.28));
      const cost = Math.round(usd * USD_IQD);
      const extId = `${asin}-${String(it.color || 'std')}-${idx}`;
      const sku = `DS-${asin}-${idx.toString(36).toUpperCase()}`;
      creates.push({
        nameEn: title,
        nameCkb: title,
        nameAr: title,
        category: String(it.category || 'Marketplace').slice(0, 80),
        brand: String(it.brand || 'Amazon').slice(0, 80),
        summary: JSON.stringify({ en: title, ckb: title, ar: title }),
        salePrice: retail,
        listPrice: retail,
        priceTiers: [{ moq: 1, price: retail }],
        isAvailable: true,
        sellerId,
        image,
        images: [image],
        videoUrl: demoVideo,
        fulfillmentMode: 'DROPSHIP',
        sourceStore: store,
        sourceUrl: url,
        sourceExternalId: extId.slice(0, 64),
        sourceCurrency: 'USD',
        sourceCostIqd: cost,
        dropshipStatus: 'READY',
        _sku: sku,
        _retail: retail,
      });
    }

    if (!creates.length) {
      cp.index = i + batchSize;
      saveCp(cp);
      continue;
    }

    // Skip already-imported external ids
    const extIds = creates.map((c) => c.sourceExternalId);
    const existing = await prisma.product.findMany({
      where: { sourceExternalId: { in: extIds } },
      select: { sourceExternalId: true },
    });
    const have = new Set(existing.map((e) => e.sourceExternalId));
    const fresh = creates.filter((c) => !have.has(c.sourceExternalId));
    cp.skipped += creates.length - fresh.length;

    for (const row of fresh) {
      const { _sku, _retail, ...data } = row;
      try {
        await prisma.$transaction(async (tx) => {
          const p = await tx.product.create({ data });
          await tx.productVariant.create({
            data: {
              productId: p.id,
              sku: _sku,
              attributes: {},
              retailPrice: _retail,
              wholesalePrice: _retail,
              dividerPrice: _retail,
              stock: 99999,
              stockReserved: 0,
              isAvailable: true,
            },
          });
        });
        cp.created++;
      } catch (e) {
        cp.failed++;
      }
    }

    cp.index = i + batchSize;
    saveCp(cp);
    if (cp.created % 200 < batchSize) {
      console.log(`progress created=${cp.created}/${TARGET} index=${cp.index} failed=${cp.failed} skipped=${cp.skipped}`);
    }
  }

  const totals = {
    created: cp.created,
    failed: cp.failed,
    skipped: cp.skipped,
    products: await prisma.product.count(),
    available: await prisma.product.count({ where: { isAvailable: true } }),
    dropship: await prisma.product.count({
      where: { fulfillmentMode: 'DROPSHIP' },
    }),
    withVideo: await prisma.product.count({
      where: { videoUrl: { not: null } },
    }),
  };
  console.log(JSON.stringify(totals, null, 2));
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
