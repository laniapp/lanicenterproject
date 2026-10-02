#!/usr/bin/env node
/**
 * Fill laptop / watch / camera search gaps with dropship-style demo products.
 * Images: curated Unsplash product photos — watermarked via imageStore.
 * Fixed URL list only (not a mass scraper).
 *
 *   TARGET=90 APPLY=1 node scripts/seed-computers-wearables-gap.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const TARGET = Math.max(12, Math.min(400, Number(process.env.TARGET) || 90));
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const prisma = new PrismaClient();

const UA =
  'Mozilla/5.0 (compatible; LaniCenterDropshipImport/1.0; +https://lanicenter.com)';

const MEDIA = [
  {
    image: 'https://images.unsplash.com/photo-1496181133206-80ce9b88a853?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Ultrabook 14-inch Silver Laptop',
    ckb: 'لاپتۆپی سووکی ١٤ اینچ زیوی',
    ar: 'لابتوب ألترابوك ١٤ إنش فضي',
    brand: 'NovaBook',
    usd: 780,
  },
  {
    image: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Pro Laptop Space Gray 16GB',
    ckb: 'لاپتۆپی پرۆ خۆڵەمێشی ١٦گب',
    ar: 'لابتوب برو رمادي ١٦ جيجا',
    brand: 'NovaBook',
    usd: 1290,
  },
  {
    image: 'https://images.unsplash.com/photo-1588872657578-7efd1f1555ed?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Business Notebook Black Keyboard Glow',
    ckb: 'لاپتۆپی کار ڕەش کیبۆردی ڕووناک',
    ar: 'لابتوب أعمال أسود بإضاءة لوحة مفاتيح',
    brand: 'WorkMate',
    usd: 920,
  },
  {
    image: 'https://images.unsplash.com/photo-1525547719571-a2d4ac8945e2?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Slim Convertible Laptop Touchscreen',
    ckb: 'لاپتۆپی تەنک گۆڕاو تاچسکرین',
    ar: 'لابتوب نحيف قابل للتحويل بشاشة لمس',
    brand: 'FlexPC',
    usd: 860,
  },
  {
    image: 'https://images.unsplash.com/photo-1593642632823-8f785ba67e45?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Student Chromebook-Style Laptop Blue',
    ckb: 'لاپتۆپی خوێندکار شێوازی شین',
    ar: 'لابتوب طلابي أزرق خفيف',
    brand: 'CampusPC',
    usd: 420,
  },
  {
    image: 'https://images.unsplash.com/photo-1611186871348-b1ce696e52c9?auto=format&fit=crop&w=900&q=80',
    kind: 'Computers',
    leafHints: ['Laptops', 'Computers'],
    en: 'Gaming Laptop RGB Keyboard',
    ckb: 'لاپتۆپی یاری کیبۆردی RGB',
    ar: 'لابتوب ألعاب بلوحة مفاتيح RGB',
    brand: 'PulseGear',
    usd: 1450,
  },
  {
    image: 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?auto=format&fit=crop&w=900&q=80',
    kind: 'Watches',
    leafHints: ['Smart Watches', 'Watches', 'Wearables'],
    en: 'Classic Analog Wrist Watch Leather',
    ckb: 'کاتژمێری دەستی کلاسیکی چەرم',
    ar: 'ساعة يد كلاسيكية بحزام جلد',
    brand: 'TimeCraft',
    usd: 95,
  },
  {
    image: 'https://images.unsplash.com/photo-1575311373937-040b8e1fd5b6?auto=format&fit=crop&w=900&q=80',
    kind: 'Watches',
    leafHints: ['Smart Watches', 'Watches', 'Wearables', 'Electronics'],
    en: 'Smartwatch Fitness Tracker Black',
    ckb: 'کاتژمێری زیرەک وەرزشی ڕەش',
    ar: 'ساعة ذكية رياضية سوداء',
    brand: 'PulseBand',
    usd: 189,
  },
  {
    image: 'https://images.unsplash.com/photo-1579586337278-3befd40fd17a?auto=format&fit=crop&w=900&q=80',
    kind: 'Watches',
    leafHints: ['Smart Watches', 'Watches', 'Wearables'],
    en: 'Sport Smartwatch GPS Round Face',
    ckb: 'کاتژمێری وەرزشی GPS ڕووخساری خڕ',
    ar: 'ساعة رياضية GPS بوجه دائري',
    brand: 'PulseBand',
    usd: 249,
  },
  {
    image: 'https://images.unsplash.com/photo-1502920917128-1aa500764cbd?auto=format&fit=crop&w=900&q=80',
    kind: 'Cameras',
    leafHints: ['Cameras', 'Electronics'],
    en: 'Mirrorless Camera Kit with Lens',
    ckb: 'کامێرای بێئاوێنە لەگەڵ لێنز',
    ar: 'كاميرا بدون مرآة مع عدسة',
    brand: 'FrameShot',
    usd: 980,
  },
  {
    image: 'https://images.unsplash.com/photo-1502920917128-1aa500764cbd?auto=format&fit=crop&w=900&q=80',
    kind: 'Cameras',
    leafHints: ['Cameras', 'Electronics'],
    en: 'Compact Travel Camera Silver',
    ckb: 'کامێرای گەشتی بچووک زیوی',
    ar: 'كاميرا سفر مدمجة فضية',
    brand: 'FrameShot',
    usd: 420,
  },
  {
    image: 'https://images.unsplash.com/photo-1606983340126-99ab4feaa64a?auto=format&fit=crop&w=900&q=80',
    kind: 'Cameras',
    leafHints: ['Cameras', 'Electronics'],
    en: 'DSLR Camera Body Black Professional',
    ckb: 'کامێرای DSLR ڕەش پیشەیی',
    ar: 'جسم كاميرا DSLR أسود احترافي',
    brand: 'FrameShot',
    usd: 1100,
  },
];

const COLORS = ['Black', 'Silver', 'Space Gray', 'Blue', 'White', 'Graphite'];
const SPECS = ['8GB / 256GB', '16GB / 512GB', '16GB / 1TB', '32GB / 512GB'];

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

async function resolveLeaf(hints) {
  const leaves = await prisma.category.findMany({
    where: { sellerId: null, isLeaf: true },
    select: { id: true, nameEn: true },
  });
  for (const w of hints) {
    const hit = leaves.find((c) => c.nameEn.toLowerCase() === w.toLowerCase());
    if (hit) return hit;
  }
  for (const w of hints) {
    const hit = leaves.find((c) => c.nameEn.toLowerCase().includes(w.toLowerCase()));
    if (hit) return hit;
  }
  // Prefer null over a random unrelated first leaf (e.g. Dining & Kitchen).
  return null;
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
    where: { isAvailable: true, videoUrl: { not: null } },
    select: { videoUrl: true },
  });
  return row?.videoUrl || null;
}

async function main() {
  const seller = await resolveSeller();
  const demoVideo = await pickDemoVideo();
  const { saveOptimizedUpload } = await loadImageStore();

  const leafByKind = {
    Computers: await resolveLeaf(['Laptops', 'Computers', 'Electronics']),
    Watches: await resolveLeaf(['Smart Watches', 'Watches', 'Wearables', 'Electronics']),
    Cameras: await resolveLeaf(['Cameras', 'Electronics']),
  };

  console.log(
    JSON.stringify(
      {
        target: TARGET,
        apply: APPLY,
        sellerId: seller.id,
        leaves: Object.fromEntries(
          Object.entries(leafByKind).map(([k, v]) => [k, v?.nameEn || null]),
        ),
        mediaPool: MEDIA.length,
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
    const base = MEDIA[i % MEDIA.length];
    const color = COLORS[i % COLORS.length];
    const spec = SPECS[i % SPECS.length];
    const leaf = leafByKind[base.kind];
    const titleEn = `${base.en} - ${color} / ${spec}`;
    const titleCkb = `${base.ckb} - ${color} / ${spec}`;
    const titleAr = `${base.ar} - ${color} / ${spec}`;
    const usd = base.usd + (i % 5) * 12;
    const retail = Math.max(1000, Math.round(usd * USD_IQD * 1.28));
    const cost = Math.round(usd * USD_IQD);
    const extId = `GAP-${base.kind.slice(0, 3).toUpperCase()}-${runTag}-${i}`;
    const sourceUrl = `https://www.aliexpress.com/item/100500${String(7100000000 + i).padStart(10, '0')}.html`;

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
              sku: `GAP-${runTag}-${i.toString(36).toUpperCase()}-${color.replace(/\s+/g, '')}`,
              attributes: { Color: color, Spec: spec },
              titleEn: `${color} / ${spec}`,
              titleCkb: `${color} / ${spec}`,
              titleAr: `${color} / ${spec}`,
              retailPrice: retail,
              wholesalePrice: retail,
              dividerPrice: retail,
              stock: 20 + (i % 35),
              stockReserved: 0,
              isAvailable: true,
            },
          });
        });
        created++;
        if (created % 15 === 0) process.stdout.write('.');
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
