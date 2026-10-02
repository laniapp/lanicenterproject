#!/usr/bin/env node
/**
 * Fill footwear/bags search gaps with dropship-style demo products.
 * Images: curated public product photos (Unsplash) — watermarked via imageStore.
 * Not a mass scraper; fixed URL list only.
 *
 *   TARGET=120 APPLY=1 node scripts/seed-footwear-bags-gap.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const APPLY = process.env.APPLY === '1';
const TARGET = Math.max(12, Math.min(400, Number(process.env.TARGET) || 120));
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const prisma = new PrismaClient();

const UA =
  'Mozilla/5.0 (compatible; LaniCenterDropshipImport/1.0; +https://lanicenter.com)';

/** Real product-photo URLs (not Amazon P/ stubs). Fixed curated list. */
const MEDIA = [
  {
    image: 'https://images.unsplash.com/photo-1542291026-7eec264c27ff?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Men Running Sneakers Lightweight Mesh',
    ckb: 'پێڵاوی ڕاکردنی پیاوان تۆڕی سووک',
    ar: 'حذاء جري رجالي شبكة خفيفة',
    brand: 'StrideRun',
    usd: 55,
  },
  {
    image: 'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Women White Training Shoes',
    ckb: 'پێڵاوی ڕاهێنانی ژنان سپی',
    ar: 'حذاء تدريب نسائي أبيض',
    brand: 'StrideRun',
    usd: 62,
  },
  {
    image: 'https://images.unsplash.com/photo-1595950653106-6c9ebd614d3a?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Classic Low-Top Sneakers Unisex',
    ckb: 'پێڵاوی کلاسیکی نزم یەکسان',
    ar: 'حذاء رياضي كلاسيكي منخفض',
    brand: 'UrbanStep',
    usd: 48,
  },
  {
    image: 'https://images.unsplash.com/photo-1606107557195-0e29a4b5b4aa?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Men Leather Casual Shoes Brown',
    ckb: 'پێڵاوی ڕۆژانەی چەرم قاوەیی',
    ar: 'حذاء كاجوال جلدي بني',
    brand: 'Stride',
    usd: 72,
  },
  {
    image: 'https://images.unsplash.com/photo-1549298916-b41d501d3772?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'High-Top Canvas Sneakers Black',
    ckb: 'پێڵاوی باڵای کانڤاس ڕەش',
    ar: 'حذاء قماش عالي أسود',
    brand: 'UrbanStep',
    usd: 44,
  },
  {
    image: 'https://images.unsplash.com/photo-1560769629-975ec94e6a86?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Kids Colorful Light-Up Sneakers',
    ckb: 'پێڵاوی منداڵانی ڕەنگاو ڕووناک',
    ar: 'حذاء أطفال مضيء ملون',
    brand: 'KidStep',
    usd: 36,
  },
  {
    image: 'https://images.unsplash.com/photo-1551107696-a4b0c5a0d9a2?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Women Heeled Ankle Boots',
    ckb: 'پێڵاوی ژنان بۆت بە پاشە',
    ar: 'بوت كاحل نسائي بكعب',
    brand: 'Stride',
    usd: 85,
  },
  {
    image: 'https://images.unsplash.com/photo-1515347619252-60a4bf4fff4f?auto=format&fit=crop&w=900&q=80',
    kind: 'Footwear',
    en: 'Summer Sandals Flat Comfort',
    ckb: 'سەندەڵی هاوینە ئاسوودە',
    ar: 'صندل صيفي مريح',
    brand: 'CoastWalk',
    usd: 32,
  },
  {
    image: 'https://images.unsplash.com/photo-1553062407-98eeb64c6a62?auto=format&fit=crop&w=900&q=80',
    kind: 'Bags',
    en: 'Travel Backpack 30L Water Resistant',
    ckb: 'جانتای پشت ٣٠ لیتر دژە ئاو',
    ar: 'حقيبة ظهر سفر ٣٠ لتر مقاومة للماء',
    brand: 'TrailPack',
    usd: 65,
  },
  {
    image: 'https://images.unsplash.com/photo-1584917865442-de89df76afd3?auto=format&fit=crop&w=900&q=80',
    kind: 'Bags',
    en: 'Red Leather Handbag Classic',
    ckb: 'جانتای دەستی چەرم سوور',
    ar: 'حقيبة يد جلدية حمراء',
    brand: 'CarryCo',
    usd: 78,
  },
  {
    image: 'https://images.unsplash.com/photo-1594223274512-ad4803739b7c?auto=format&fit=crop&w=900&q=80',
    kind: 'Bags',
    en: 'Brown Leather Shoulder Bag',
    ckb: 'جانتای شانەی چەرم قاوەیی',
    ar: 'حقيبة كتف جلدية بنية',
    brand: 'CarryCo',
    usd: 68,
  },
  {
    image: 'https://images.unsplash.com/photo-1553062407-98eeb64c6a62?auto=format&fit=crop&w=900&q=80',
    kind: 'Bags',
    en: 'Everyday Canvas Backpack',
    ckb: 'جانتای پشتی کانڤاس ڕۆژانە',
    ar: 'حقيبة ظهر قماش يومية',
    brand: 'TrailPack',
    usd: 42,
  },
];

const COLORS = ['Black', 'White', 'Navy', 'Brown', 'Grey', 'Red', 'Beige', 'Pink'];
const SIZES_SHOE = ['38', '39', '40', '41', '42', '43', '44'];
const SIZES_BAG = ['Small', 'Medium', 'Large'];

async function loadImageStore() {
  return import('../dist/utils/imageStore.js');
}

async function resolveSeller() {
  const row = await prisma.seller.findFirst({
    where: { isActive: true },
    orderBy: { createdAt: 'asc' },
    select: { id: true, name: true },
  });
  if (!row) throw new Error('no active seller');
  return row;
}

async function resolveLeaf(kind) {
  const want = kind === 'Bags' ? ['Bags', 'Backpacks', 'Clothing'] : ['Shoes', 'Kids Shoes', 'Clothing'];
  const leaves = await prisma.category.findMany({
    where: { sellerId: null, isLeaf: true },
    select: { id: true, nameEn: true },
  });
  for (const w of want) {
    const hit = leaves.find((c) => c.nameEn.toLowerCase() === w.toLowerCase());
    if (hit) return hit;
  }
  return leaves[0] || null;
}

async function fetchJpeg(url) {
  const res = await fetch(url, {
    redirect: 'follow',
    headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
  });
  if (!res.ok) throw new Error(`image HTTP ${res.status}`);
  const buf = Buffer.from(await res.arrayBuffer());
  if (buf.length < 800) throw new Error('image too small');
  return buf;
}

async function pickDemoVideo() {
  const row = await prisma.product.findFirst({
    where: { videoUrl: { not: null }, isAvailable: true },
    orderBy: { createdAt: 'desc' },
    select: { videoUrl: true },
  });
  return row?.videoUrl || null;
}

async function main() {
  const { saveOptimizedUpload } = await loadImageStore();
  const seller = await resolveSeller();
  const shoeLeaf = await resolveLeaf('Footwear');
  const bagLeaf = await resolveLeaf('Bags');
  const demoVideo = await pickDemoVideo();

  const mediaPool = MEDIA.filter((m) => {
    const kindFilter = String(process.env.KIND || '').toLowerCase();
    if (kindFilter === 'bags') return m.kind === 'Bags';
    if (kindFilter === 'footwear') return m.kind === 'Footwear';
    return true;
  });
  if (!mediaPool.length) throw new Error('empty media pool for KIND filter');

  console.log(
    JSON.stringify(
      {
        target: TARGET,
        apply: APPLY,
        sellerId: seller.id,
        shoeLeaf: shoeLeaf?.nameEn,
        bagLeaf: bagLeaf?.nameEn,
        mediaPool: mediaPool.length,
        hasVideo: Boolean(demoVideo),
      },
      null,
      2,
    ),
  );

  const imgCache = new Map();
  let created = 0;
  let failed = 0;
  const runTag = Date.now().toString(36);

  for (let i = 0; i < TARGET; i++) {
    const base = mediaPool[i % mediaPool.length];
    const color = COLORS[i % COLORS.length];
    const isBag = base.kind === 'Bags';
    const size = isBag ? SIZES_BAG[i % SIZES_BAG.length] : SIZES_SHOE[i % SIZES_SHOE.length];
    const leaf = isBag ? bagLeaf : shoeLeaf;
    const titleEn = `${base.en} - ${color} / ${size}`;
    const titleCkb = `${base.ckb} - ${color} / ${size}`;
    const titleAr = `${base.ar} - ${color} / ${size}`;
    const usd = base.usd + (i % 5) * 3;
    const retail = Math.max(1000, Math.round(usd * USD_IQD * 1.28));
    const cost = Math.round(usd * USD_IQD);
    const extId = `GAP-${base.kind.slice(0, 3).toUpperCase()}-${runTag}-${i}`;
    const sourceUrl = `https://www.aliexpress.com/item/100500${String(7000000000 + i).padStart(10, '0')}.html`;

    let publicUrl = imgCache.get(base.image);
    if (!publicUrl && APPLY) {
      try {
        const buf = await fetchJpeg(base.image);
        const stem = `gap-${base.kind.toLowerCase()}-${runTag}-${i.toString(36)}`;
        const saved = await saveOptimizedUpload(buf, 'products', stem, seller.id, {
          watermark: true,
        });
        publicUrl = saved.publicUrl;
        imgCache.set(base.image, publicUrl);
      } catch (e) {
        console.error(`[fail-img] ${base.en}: ${e.message}`);
        failed++;
        continue;
      }
    } else if (!APPLY) {
      publicUrl = `(dry ${base.image.slice(0, 48)})`;
    }

    if (APPLY) {
      try {
        await prisma.$transaction(async (tx) => {
          const product = await tx.product.create({
            data: {
              nameEn: titleEn.slice(0, 180),
              nameCkb: titleCkb.slice(0, 180),
              nameAr: titleAr.slice(0, 180),
              category: base.kind,
              categoryId: leaf?.id || null,
              brand: base.brand,
              summary: JSON.stringify({ en: titleEn, ckb: titleCkb, ar: titleAr }),
              salePrice: retail,
              listPrice: retail,
              priceTiers: [{ moq: 1, price: retail }],
              isAvailable: true,
              sellerId: seller.id,
              image: publicUrl,
              images: [publicUrl],
              videoUrl: demoVideo,
              fulfillmentMode: 'DROPSHIP',
              sourceStore: 'ALIEXPRESS',
              sourceUrl,
              sourceExternalId: extId.slice(0, 64),
              sourceCurrency: 'USD',
              sourceCostIqd: cost,
              dropshipStatus: 'READY',
            },
          });
          await tx.productVariant.create({
            data: {
              productId: product.id,
              sku: `GAP-${runTag}-${i.toString(36).toUpperCase()}-${String(size).replace(/\s+/g, '')}`,
              attributes: { Color: color, Size: size },
              titleEn: `${color} / ${size}`,
              titleCkb: `${color} / ${size}`,
              titleAr: `${color} / ${size}`,
              retailPrice: retail,
              wholesalePrice: retail,
              dividerPrice: retail,
              stock: 25 + (i % 40),
              stockReserved: 0,
              isAvailable: true,
            },
          });
        });
        created++;
        if (created % 20 === 0) process.stdout.write('.');
      } catch (e) {
        failed++;
        console.error(`[fail-db] ${extId}: ${e.message}`);
      }
    } else {
      created++;
    }
  }

  console.log('');
  console.log(JSON.stringify({ created, failed, apply: APPLY }, null, 2));

  if (APPLY && created > 0) {
    try {
      const search = await import('../dist/services/searchIndex.js');
      if (typeof search.invalidateSearchIndex === 'function') {
        await search.invalidateSearchIndex();
        console.log('[seed] search index invalidated');
      }
    } catch (e) {
      console.warn('[seed] search invalidate skipped:', e.message);
    }
  }

  await prisma.$disconnect();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
