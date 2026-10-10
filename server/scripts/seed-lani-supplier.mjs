/**
 * Seed Hajj/Umrah catalog for brand «ناوەندی لانی» / Lani Center (Iraq IQD approx retail).
 *
 *   node scripts/seed-lani-supplier.mjs
 */
import 'dotenv/config';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const __dir = dirname(fileURLToPath(import.meta.url));
const BRAND = 'ناوەندی لانی';
function loadNames() {
  for (const file of ['_lani_names.json', '_sana_names.json']) {
    try {
      return JSON.parse(readFileSync(join(__dir, file), 'utf8'));
    } catch {
      /* try next */
    }
  }
  console.warn('No _lani_names.json found — using empty name list');
  return [];
}
const names = loadNames();

/** Category stock photos (Unsplash) — keep IDs that still 200; avoid known-dead. */
const IMAGES = {
  water:
    'https://images.unsplash.com/photo-1602143407151-7111542de6e8?w=800&q=80',
  dates:
    'https://images.unsplash.com/photo-1606914469633-bd39206ea739?w=800&q=80',
  belt:
    'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=800&q=80',
  ihram:
    'https://images.unsplash.com/photo-1584551246679-0daf3d275d0f?w=800&q=80',
  prayer:
    'https://images.unsplash.com/photo-1609599006353-e629aaabfeae?w=800&q=80',
  perfume:
    'https://images.unsplash.com/photo-1541643600914-78b084683601?w=800&q=80',
  tasbih:
    'https://images.unsplash.com/photo-1609619385002-f40f1df9b7eb?w=800&q=80',
  gift:
    'https://images.unsplash.com/photo-1513885535751-8b9238bd345a?w=800&q=80',
  clothes:
    'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=800&q=80',
  bottle:
    'https://images.unsplash.com/photo-1602143407151-7111542de6e8?w=800&q=80',
  counter:
    'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=800&q=80',
  miswak:
    'https://images.unsplash.com/photo-1607613009820-a29f7bb81c04?w=800&q=80',
  quran:
    'https://images.unsplash.com/photo-1609599006353-e629aaabfeae?w=800&q=80',
  henna:
    'https://images.unsplash.com/photo-1616394584738-fc6e612e71b9?w=800&q=80',
  cap:
    'https://images.unsplash.com/photo-1588850561407-ed78c282e89b?w=800&q=80',
  tray:
    'https://images.unsplash.com/photo-1513885535751-8b9238bd345a?w=800&q=80',
  rose:
    'https://images.unsplash.com/photo-1541643600914-78b084683601?w=800&q=80',
  scarf:
    'https://images.unsplash.com/photo-1601924994987-69e26d50dc26?w=800&q=80',
  kids:
    'https://images.unsplash.com/photo-1566576912321-d58ddd7a6088?w=800&q=80',
  stand:
    'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=800&q=80',
  default:
    'https://images.unsplash.com/photo-1609619385002-f40f1df9b7eb?w=800&q=80',
};

/**
 * Rough Iraq (Kurdistan/Iraq) retail IQD for Iranian-origin Hajj goods.
 * Bands are approximate street/wholesale-shop levels — not official quotes.
 */
function metaFor(name) {
  const n = name;

  if (/زمزم|ئاوی\s*زمزم/.test(n)) {
    let retail = 8000;
    if (/٥\s*لیتر|5\s*ل/.test(n)) retail = 28000;
    else if (/٢٠٠|200/.test(n)) retail = 22000;
    else if (/١٠٠|100/.test(n)) retail = 18000;
    else if (/٦٠|60/.test(n)) retail = 15000;
    else if (/١\s*لیتر|1\s*ل/.test(n)) retail = 9000;
    return cat('Zamzam Water', 'ئاوی زەمزەم', IMAGES.water, retail);
  }
  if (/خورما|عەجوە/.test(n) && !/سینی|بۆکس|توور|تورە|دەبە|بوتڵ/.test(n)) {
    return cat('Dates', 'خورما', IMAGES.dates, 42000);
  }
  if (/کەمەربەند/.test(n)) {
    const retail = /ئەسڵ|اصل/.test(n) ? 12000 : /نیتاق/.test(n) ? 9000 : 6000;
    return cat('Belts', 'کەمەربەند', IMAGES.belt, retail);
  }
  if (/ئیحرام|إحرام/.test(n)) {
    const retail = /ڕیشوو|ریشو/.test(n) ? 32000 : 22000;
    return cat('Ihram', 'ئیحرام', IMAGES.ihram, retail);
  }
  if (/بەرماڵ|برماڵ|سجاده|سجاد/.test(n)) {
    let retail = 18000;
    if (/قەدیفە.*ئەستور|٩٥٠|850|٩٥٠گم|٨٥٠/.test(n)) retail = 75000;
    else if (/١٢٠\s*بە\s*٨٠|قوتوو|فەرشی/.test(n)) retail = 65000;
    else if (/تورکی.*٤٠٠|تورکی.*ئەسڵ|٨٥٠|٩٥٠/.test(n)) retail = 55000;
    else if (/تورکی|زیرەک|جانتای|دوو\s*پایە/.test(n)) retail = 35000;
    else if (/مناڵ|تەنک|چینی|سادە/.test(n)) retail = 15000;
    return cat('Prayer Mats', 'بەرماڵ', IMAGES.prayer, retail);
  }
  if (/عەتر|میسک|عەمبەر|مسك|عنبر/.test(n)) {
    let retail = 8000;
    if (/١٠٠|100/.test(n)) retail = 35000;
    else if (/٥٠|50/.test(n)) retail = 22000;
    else if (/٣٠|30|٢٦٦|266/.test(n)) retail = 15000;
    else if (/٨مل|٨\s*مل|8\s*مل/.test(n)) retail = 10000;
    else if (/٣مل|٣\s*مل|3\s*مل/.test(n)) retail = 5000;
    else if (/قتوو|پڕۆفیو|الطهارة/.test(n)) retail = 18000;
    return cat('Perfume', 'عەتر', IMAGES.perfume, retail);
  }
  if (/تەسبیح|تسبيح/.test(n)) {
    let retail = 7000;
    if (/مرواری|فسفۆڕ.*١٠١|١٨یی|زۆر\s*گەورە|کریستاڵ.*گەورە/.test(n))
      retail = 28000;
    else if (/١٠١|فایبەر|سیمدار|صدف|هەڵواسین/.test(n)) retail = 15000;
    else if (/٣٣|شوشە|پۆلیستەر|ئاسن/.test(n)) retail = 8000;
    return cat('Tasbih', 'تەسبیح', IMAGES.tasbih, retail);
  }
  if (/مەدالیا|توحفە|أسماء|تابلۆ|بۆکسی.*کەعب|مجسم/.test(n)) {
    let retail = 18000;
    if (/لید|گەورە|M-47|M-48|هێکسای\s*گەورە/.test(n)) retail = 45000;
    else if (/بچووک|M-42|M-43|s-190/.test(n)) retail = 12000;
    return cat('Souvenirs', 'توحفە و مەدالیا', IMAGES.gift, retail);
  }
  if (/کراس|بیجام|جل|دشداش|ثوب/.test(n)) {
    let retail = 35000;
    if (/٥٢|٦٢|ئەصڵ|ئەسڵ|دووپارچە/.test(n)) retail = 65000;
    else if (/٢٠\s*بۆ\s*٣٠|مناڵ|حجم\s*٢٠/.test(n)) retail = 28000;
    return cat('Clothing', 'جل و دشداشە', IMAGES.clothes, retail);
  }
  if (/پەرداخ|بوتڵ|دەبە|توورەک|تورەک|بۆکسی\s*خورما|بۆکسی\s*بەتاڵ/.test(n)) {
    let retail = 12000;
    if (/٢٥\s*عددی|هەرەمی|قەدیفە\s*٢٥/.test(n)) retail = 22000;
    else if (/١٢|قردێلە/.test(n)) retail = 15000;
    else if (/شفاف|100ی|شاموا/.test(n)) retail = 18000;
    return cat('Packaging', 'بۆکس و کیسە', IMAGES.bottle, retail);
  }
  if (/عداد|عەداد|زیکر|ذکر/.test(n)) {
    let retail = 8000;
    if (/زیرەک|قیاسات|لید|سەعات/.test(n)) retail = 22000;
    else if (/موستیلە|جەڕەس|گوڵ/.test(n)) retail = 15000;
    return cat('Dhikr Counters', 'عەدادی زیکر', IMAGES.counter, retail);
  }
  if (/سیواک/.test(n)) {
    const retail = /٥٠|٤٠|قەباغ/.test(n) ? 18000 : 7000;
    return cat('Miswak', 'سیواک', IMAGES.miswak, retail);
  }
  if (/سێتی/.test(n)) {
    let retail = 35000;
    if (/قورئان.*بەرماڵ|سەعات.*موستیلە/.test(n)) retail = 55000;
    return cat('Gift Sets', 'سێت', IMAGES.gift, retail);
  }
  if (/عەلاگە|علاقة|حاج|عومر/.test(n)) {
    const retail = /گەورە|١کگم/.test(n) ? 25000 : /وەصەت/.test(n) ? 15000 : 8000;
    return cat('Hangings', 'عەلاگە', IMAGES.gift, retail);
  }
  if (/قەڵەم\s*قورئان|قلم/.test(n)) {
    let retail = 12000;
    if (/ئاڵتوون|وەزیری|گەورە/.test(n) ) retail = 28000;
    else if (/ئەلەمنیۆم|پاکەتیی\s*گەورە/.test(n)) retail = 18000;
    return cat('Quran Pens', 'قەڵەمی قورئان', IMAGES.quran, retail);
  }
  if (/قورئان|قوئان|تەفسیر|قرآن/.test(n)) {
    let retail = 25000;
    if (/تەفسیر|جمع\s*جوامعی|جوامعی.*QR|وزیری.*بۆکس/.test(n)) retail = 85000;
    else if (/وزیری|وەزیری|جوامعی|مجزء/.test(n)) retail = 55000;
    else if (/بچووک|١٠\s*دانە|10\s*×/.test(n)) retail = 18000;
    return cat('Quran', 'قورئان', IMAGES.quran, retail);
  }
  if (/کلی\s*چاو|خەنە|کلدان|كحل|حنا/.test(n)) {
    const retail = /کلدان.*ئەسڵ|دار/.test(n) ? 12000 : 6000;
    return cat('Henna & Kohl', 'خەنە و کلی', IMAGES.henna, retail);
  }
  if (/کڵاو|طاق|طاقية/.test(n)) {
    const retail = /ڕەق|ئاسڵ|تورکی/.test(n) ? 18000 : 10000;
    return cat('Caps', 'کڵاو', IMAGES.cap, retail);
  }
  if (/سینی|کوپ|قۆری|سينی/.test(n)) {
    const retail = /سێت|قۆری/.test(n) ? 35000 : /١٢\s*دانە/.test(n) ? 22000 : 12000;
    return cat('Trays & Cups', 'سینی و کوپ', IMAGES.tray, retail);
  }
  if (/گوڵاو|ورد|گلاب/.test(n)) {
    const retail = /pash|ئەسڵ\s*هیندی|عمبر|میسل/.test(n) ? 18000 : 8000;
    return cat('Rose Water', 'گوڵاو', IMAGES.rose, retail);
  }
  if (/لەچک|لچک|شال/.test(n)) {
    let retail = 12000;
    if (/حەریر|ئەسڵ|خەتوردی|دوو\s*دیو\s*ئەسڵ/.test(n)) retail = 28000;
    else if (/زستانە|ملپێچ|بریقە/.test(n)) retail = 18000;
    return cat('Scarves', 'لەچک', IMAGES.scarf, retail);
  }
  if (/بازنی|کامێرا|ملوانک|موستیلە|دەسبەند|دووربین|گوارە|یاری\s*ئاوی|سەعاتی\s*مناڵ/.test(n)) {
    let retail = 10000;
    if (/کامێرا.*سەعات|وەصەت|شریت/.test(n)) retail = 22000;
    return cat('Kids Accessories', 'یاری و ئیکسسوار', IMAGES.kids, retail);
  }
  if (/تەختە|ستاند/.test(n)) {
    let retail = 18000;
    if (/گەورە|گوێز|ستیل|S-167/.test(n)) retail = 45000;
    else if (/بچووک|پلاستیک/.test(n)) retail = 12000;
    return cat('Quran Stands', 'تەختە و ستاند', IMAGES.stand, retail);
  }
  return cat('Hajj Goods', 'کەلوپەلی حەج', IMAGES.default, 15000);
}

function cat(categoryEn, categoryCkb, image, retail) {
  const wholesale = Math.round(retail * 0.78);
  const divider = Math.round(retail * 0.68);
  const paid = Math.round(retail * 1.08);
  return {
    category: categoryEn,
    categoryCkb,
    image,
    retail,
    wholesale,
    divider,
    paid,
  };
}

function skuFor(i, name) {
  const slug = String(i + 1).padStart(3, '0');
  return `LANI-${slug}`;
}

async function resolveSeller() {
  const envId = String(process.env.STOREFRONT_ORG_ID || '').trim();
  if (envId) {
    const org = await prisma.seller.findUnique({
      where: { id: envId },
      select: { id: true, name: true },
    });
    if (org) return org;
  }
  let seller = await prisma.seller.findFirst({
    where: {
      OR: [
        { name: { equals: BRAND } },
        { name: { equals: 'Lani Center', mode: 'insensitive' } },
        { name: { contains: 'Lani', mode: 'insensitive' } },
        { name: { contains: 'لانی' } },
        // Pre-Lani brand still present on some DBs:
        { name: { equals: 'sana', mode: 'insensitive' } },
        { name: { contains: 'سانا' } },
      ],
    },
    select: { id: true, name: true },
  });
  if (seller) {
    if (seller.name !== BRAND) {
      seller = await prisma.seller.update({
        where: { id: seller.id },
        data: { name: BRAND },
        select: { id: true, name: true },
      });
    }
    return seller;
  }
  return prisma.seller.findFirst({
    where: { isActive: true },
    select: { id: true, name: true },
    orderBy: { createdAt: 'asc' },
  });
}

async function main() {
  const seller = await resolveSeller();
  if (!seller) {
    console.error('No seller found.');
    process.exit(1);
  }
  console.log(`Seller: ${seller.name} (${seller.id})`);
  console.log(`Seeding ${names.length} products as brand «${BRAND}» (Iraq IQD)…`);

  let upserted = 0;
  for (let i = 0; i < names.length; i++) {
    const nameCkb = names[i];
    const m = metaFor(nameCkb);
    const sku = skuFor(i, nameCkb);
    const data = {
      sku,
      nameEn: nameCkb,
      nameCkb,
      nameAr: nameCkb,
      category: m.category,
      brand: BRAND,
      colors: null,
      productType: m.categoryCkb,
      productModel: null,
      size: null,
      summary: `${m.categoryCkb} — نرخی نزیکەی بازاڕی عێراق`,
      paidPriceUsd: m.paid,
      wholesalePriceUsd: m.wholesale,
      retailPriceUsd: m.retail,
      dividerPriceUsd: m.divider,
      costPriceUsd: m.wholesale,
      basePriceUsd: m.retail,
      wholesaleMoq: 5,
      dividerMoq: 20,
      isAvailable: true,
      stockSuly: 50,
      stockErbil: 20,
      stockReserved: 0,
      image: m.image,
      sellerId: seller.id,
    };
    await prisma.product.upsert({
      where: { sku },
      create: data,
      update: data,
    });
    upserted += 1;
    if (upserted % 50 === 0) console.log(`  … ${upserted}/${names.length}`);
  }

  const total = await prisma.product.count({
    where: { sellerId: seller.id, brand: BRAND },
  });
  console.log(`Done. Upserted ${upserted}. Brand «${BRAND}» now has ${total} products.`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
