#!/usr/bin/env node
/**
 * Fill TV / tablet / desktop search gaps with dropship-style demo products.
 * Images: curated Unsplash product photos — watermarked via imageStore.
 * Fixed URL list only (not a mass scraper).
 *
 *   TARGET=120 APPLY=1 node scripts/seed-tv-tablet-desktop-gap.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const TARGET = Math.max(18, Math.min(400, Number(process.env.TARGET) || 120));
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const prisma = new PrismaClient();

const UA =
  'Mozilla/5.0 (compatible; LaniCenterDropshipImport/1.0; +https://lanicenter.com)';

const MEDIA = [
  {
    image:
      'https://images.unsplash.com/photo-1593359677879-a4bb92f829d1?auto=format&fit=crop&w=900&q=80',
    kind: 'TV',
    leafHints: ['TVs', 'Televisions', 'Electronics'],
    en: '4K Smart TV Ultra HD Living Room',
    ckb: 'تەلەفیزیۆنی زیرەک ٤ک ژووری دانیشتن',
    ar: 'تلفزيون ذكي 4K غرفة معيشة',
    brand: 'VistaView',
    usd: 420,
  },
  {
    image:
      'https://images.unsplash.com/photo-1461151304267-38535e780c79?auto=format&fit=crop&w=900&q=80',
    kind: 'TV',
    leafHints: ['TVs', 'Televisions', 'Electronics'],
    en: 'OLED Cinema TV Deep Black Bezel',
    ckb: 'تەلەفیزیۆنی OLED سینەما ڕەش',
    ar: 'تلفزيون OLED سينما بإطار أسود',
    brand: 'CinemaWall',
    usd: 980,
  },
  {
    image:
      'https://images.unsplash.com/photo-1552975084-6e027cd345c2?auto=format&fit=crop&w=900&q=80',
    kind: 'TV',
    leafHints: ['TVs', 'Televisions', 'Electronics'],
    en: 'QLED Gaming TV 120Hz Panel',
    ckb: 'تەلەفیزیۆنی یاری QLED ١٢٠ هێرتز',
    ar: 'تلفزيون ألعاب QLED بمعدل ١٢٠ هرتز',
    brand: 'PulseScreen',
    usd: 760,
  },
  {
    image:
      'https://images.unsplash.com/photo-1593359677879-a4bb92f829d1?auto=format&fit=crop&w=900&q=80',
    kind: 'TV',
    leafHints: ['TVs', 'Televisions', 'Electronics'],
    en: 'Budget LED TV Bright HDR',
    ckb: 'تەلەفیزیۆنی هەرزان LED ڕووناک',
    ar: 'تلفزيون LED اقتصادي بإضاءة HDR',
    brand: 'HomeLite',
    usd: 210,
  },
  {
    image:
      'https://images.unsplash.com/photo-1544244015-0df4b3ffc6b0?auto=format&fit=crop&w=900&q=80',
    kind: 'Tablet',
    leafHints: ['Tablets', 'Electronics'],
    en: 'Android Tablet 10-inch Silver',
    ckb: 'تابلێتی ئەندرۆید ١٠ اینچ زیوی',
    ar: 'تابلت أندرويد ١٠ إنش فضي',
    brand: 'SlateGo',
    usd: 189,
  },
  {
    image:
      'https://images.unsplash.com/photo-1561154464-82e9adf32764?auto=format&fit=crop&w=900&q=80',
    kind: 'Tablet',
    leafHints: ['Tablets', 'Electronics'],
    en: 'Pro Drawing Tablet with Stylus',
    ckb: 'تابلێتی وێنەکێشان لەگەڵ قەڵەم',
    ar: 'تابلت رسم احترافي مع قلم',
    brand: 'InkPad',
    usd: 420,
  },
  {
    image:
      'https://images.unsplash.com/photo-1585790050230-5dd28404ccb9?auto=format&fit=crop&w=900&q=80',
    kind: 'Tablet',
    leafHints: ['Tablets', 'Electronics'],
    en: 'Kids Learning Tablet Blue Case',
    ckb: 'تابلێتی منداڵان غەلافی شین',
    ar: 'تابلت أطفال بغلاف أزرق',
    brand: 'LearnTab',
    usd: 95,
  },
  {
    image:
      'https://images.unsplash.com/photo-1623126908029-58cb08a2b272?auto=format&fit=crop&w=900&q=80',
    kind: 'Tablet',
    leafHints: ['Tablets', 'Electronics'],
    en: 'Lightweight Travel Tablet Graphite',
    ckb: 'تابلێتی گەشت سووک خۆڵەمێشی',
    ar: 'تابلت سفر خفيف رمادي',
    brand: 'SlateGo',
    usd: 249,
  },
  {
    image:
      'https://images.unsplash.com/photo-1587831990711-23ca6441447b?auto=format&fit=crop&w=900&q=80',
    kind: 'Desktop',
    leafHints: ['Desktops', 'Computers', 'Electronics'],
    en: 'All-in-One Desktop Computer White',
    ckb: 'کۆمپیوتەری هەموو-لە-یەک سپی',
    ar: 'كمبيوتر مكتبي الكل في واحد أبيض',
    brand: 'DeskNova',
    usd: 680,
  },
  {
    image:
      'https://images.unsplash.com/photo-1593640408182-31c70c8268f5?auto=format&fit=crop&w=900&q=80',
    kind: 'Desktop',
    leafHints: ['Desktops', 'Computers', 'Electronics'],
    en: 'Gaming Desktop Tower RGB Fans',
    ckb: 'تاوەری یاری RGB هەواگۆڕکێ',
    ar: 'برج ألعاب مكتبي بمراوح RGB',
    brand: 'PulseGear',
    usd: 1250,
  },
  {
    image:
      'https://images.unsplash.com/photo-1587202372775-e229f172b9d7?auto=format&fit=crop&w=900&q=80',
    kind: 'Desktop',
    leafHints: ['Desktops', 'Computers', 'Electronics'],
    en: 'Office Mini PC Compact Black',
    ckb: 'کۆمپیوتەری ئۆفیس بچووک ڕەش',
    ar: 'كمبيوتر مكتب صغير أسود',
    brand: 'WorkMate',
    usd: 390,
  },
  {
    image:
      'https://images.unsplash.com/photo-1517694712202-14dd9538aa97?auto=format&fit=crop&w=900&q=80',
    kind: 'Desktop',
    leafHints: ['Desktops', 'Computers', 'Electronics'],
    en: 'Creator Workstation Dual Monitor Ready',
    ckb: 'وەرکستەیشنی دروستکەر دوو مۆنیتەر',
    ar: 'محطة عمل للمبدعين جاهزة لشاشتين',
    brand: 'FrameLab',
    usd: 1580,
  },
];

/** Kind-aware option labels so watches/cameras never inherit laptop RAM specs. */
const OPTIONS = {
  TV: ['43-inch', '50-inch', '55-inch', '65-inch', '75-inch'],
  Tablet: ['64GB Wi-Fi', '128GB Wi-Fi', '256GB Wi-Fi', '128GB LTE'],
  Desktop: ['8GB / 512GB SSD', '16GB / 1TB SSD', '32GB / 1TB SSD', '64GB / 2TB SSD'],
};

const COLORS = ['Black', 'Silver', 'Space Gray', 'White', 'Graphite', 'Blue'];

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
    const hit = leaves.find((c) =>
      c.nameEn.toLowerCase().includes(w.toLowerCase()),
    );
    if (hit) return hit;
  }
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

function optionFor(kind, i) {
  const list = OPTIONS[kind] || OPTIONS.Desktop;
  return list[i % list.length];
}

async function main() {
  const seller = await resolveSeller();
  const demoVideo = await pickDemoVideo();
  const { saveOptimizedUpload } = await loadImageStore();

  const leafByKind = {
    TV: await resolveLeaf(['TVs', 'Televisions', 'Electronics']),
    Tablet: await resolveLeaf(['Tablets', 'Electronics']),
    Desktop: await resolveLeaf(['Desktops', 'Computers', 'Electronics']),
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
    const spec = optionFor(base.kind, i);
    const leaf = leafByKind[base.kind];
    const titleEn = `${base.en} - ${color} / ${spec}`;
    const titleCkb = `${base.ckb} - ${color} / ${spec}`;
    const titleAr = `${base.ar} - ${color} / ${spec}`;
    const usd = base.usd + (i % 5) * 18;
    const retail = Math.max(1000, Math.round(usd * USD_IQD * 1.28));
    const cost = Math.round(usd * USD_IQD);
    const extId = `GAP-${base.kind.slice(0, 3).toUpperCase()}-${runTag}-${i}`;
    const sourceUrl = `https://www.aliexpress.com/item/100500${String(7200000000 + i).padStart(10, '0')}.html`;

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
              stock: 18 + (i % 40),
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
