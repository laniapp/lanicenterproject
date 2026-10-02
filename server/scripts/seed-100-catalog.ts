/**
 * Wipe seller products + categories, seed 100 products with LOCAL /uploads images
 * (2–3 gallery slots each). No external/Unsplash URLs.
 *
 *   npx tsx scripts/seed-100-catalog.ts
 */
import 'dotenv/config';
import { randomBytes } from 'crypto';
import sharp from 'sharp';
import { PrismaClient } from '@prisma/client';
import { saveOptimizedUpload, unlinkPublicUploads } from '../src/utils/imageStore.js';

const prisma = new PrismaClient();

const CATEGORIES = [
  { key: 'Furniture', nameEn: 'Furniture', nameCkb: 'کەلوپەلی ماڵ', nameAr: 'أثاث', color: '#6B4F3A' },
  { key: 'Lighting', nameEn: 'Lighting', nameCkb: 'ڕووناکی', nameAr: 'إضاءة', color: '#C9A227' },
  { key: 'Bedroom', nameEn: 'Bedroom', nameCkb: 'ژووری خەوتن', nameAr: 'غرفة نوم', color: '#7A6B8A' },
  { key: 'Storage', nameEn: 'Storage', nameCkb: 'کۆگا', nameAr: 'تخزين', color: '#4A5D4E' },
  { key: 'Decor', nameEn: 'Decor', nameCkb: 'ڕازاندنەوە', nameAr: 'ديكور', color: '#A65D4E' },
  { key: 'Office', nameEn: 'Office', nameCkb: 'ئۆفیس', nameAr: 'مكتب', color: '#3D5A6C' },
  { key: 'Living', nameEn: 'Living Room', nameCkb: 'ژووری دانیشتن', nameAr: 'غرفة معيشة', color: '#5C6B7A' },
  { key: 'Dining', nameEn: 'Dining', nameCkb: 'ژووری خواردن', nameAr: 'طعام', color: '#8B6B4A' },
];

const TEMPLATES = [
  { cat: 'Furniture', en: 'Velvet Sofa', ckb: 'سۆفای مۆخمل', ar: 'كنبة مخملية', type: 'Velvet', colors: ['Green', 'Navy', 'Beige', 'Grey'], sizes: ['2-seater', '3-seater', 'L-shape'] },
  { cat: 'Furniture', en: 'Accent Armchair', ckb: 'کورسیی دەستی', ar: 'كرسي بذراعين', type: 'Fabric', colors: ['Mustard', 'Teal', 'Cream'], sizes: ['Standard'] },
  { cat: 'Furniture', en: 'Coffee Table', ckb: 'مێزی قاوە', ar: 'طاولة قهوة', type: 'Wood', colors: ['Oak', 'Walnut', 'White'], sizes: ['90x50', '120x60'] },
  { cat: 'Furniture', en: 'TV Console', ckb: 'مێزی تەلەفزیۆن', ar: 'طاولة تلفاز', type: 'Wood', colors: ['Black', 'Oak'], sizes: ['160cm', '180cm'] },
  { cat: 'Lighting', en: 'Floor Lamp', ckb: 'چرای زەمینی', ar: 'مصباح أرضي', type: 'Metal', colors: ['Brass', 'Black', 'White'], sizes: ['150cm', '160cm'] },
  { cat: 'Lighting', en: 'Pendant Light', ckb: 'چرای هەڵواسراو', ar: 'إضاءة معلقة', type: 'Glass', colors: ['Clear', 'Smoke', 'Gold'], sizes: ['30cm', '40cm'] },
  { cat: 'Lighting', en: 'Table Lamp', ckb: 'چرای مێز', ar: 'مصباح طاولة', type: 'Ceramic', colors: ['White', 'Sage', 'Sand'], sizes: ['45cm'] },
  { cat: 'Bedroom', en: 'Upholstered Bed', ckb: 'جێگای خەوتن', ar: 'سرير منجد', type: 'Fabric', colors: ['Beige', 'Grey', 'Blue'], sizes: ['Queen', 'King'] },
  { cat: 'Bedroom', en: 'Nightstand', ckb: 'مێزی تەنیشت جێگا', ar: 'طاولة سرير', type: 'Wood', colors: ['Oak', 'White'], sizes: ['50x40'] },
  { cat: 'Bedroom', en: 'Wardrobe', ckb: 'قەفەسی جلوبەرگ', ar: 'خزانة ملابس', type: 'Wood', colors: ['White', 'Walnut'], sizes: ['180cm', '200cm'] },
  { cat: 'Storage', en: 'Bookshelf', ckb: 'ڕەفی کتێب', ar: 'رف كتب', type: 'Wood', colors: ['Walnut', 'Black', 'White'], sizes: ['180x80', '200x90'] },
  { cat: 'Storage', en: 'Sideboard', ckb: 'کابینێتی لای', ar: 'خزانة جانبية', type: 'Wood', colors: ['Oak', 'Grey'], sizes: ['160x45', '180x45'] },
  { cat: 'Storage', en: 'Shoe Cabinet', ckb: 'کابینێتی پێڵاو', ar: 'خزانة أحذية', type: 'Wood', colors: ['White', 'Oak'], sizes: ['80x30'] },
  { cat: 'Decor', en: 'Wall Mirror', ckb: 'ئاوێنەی دیوار', ar: 'مرآة جدارية', type: 'Glass', colors: ['Black', 'Gold', 'Silver'], sizes: ['60cm', '80cm'] },
  { cat: 'Decor', en: 'Area Rug', ckb: 'فەرش', ar: 'سجادة', type: 'Textile', colors: ['Red', 'Ivory', 'Blue'], sizes: ['160x230', '200x300'] },
  { cat: 'Decor', en: 'Vase Set', ckb: 'کۆمەڵە گۆزە', ar: 'طقم مزهريات', type: 'Ceramic', colors: ['White', 'Terracotta'], sizes: ['Set of 3'] },
  { cat: 'Office', en: 'Work Desk', ckb: 'مێزی کار', ar: 'مكتب عمل', type: 'Wood', colors: ['White', 'Oak', 'Black'], sizes: ['120x60', '140x70'] },
  { cat: 'Office', en: 'Office Chair', ckb: 'کورسیی ئۆفیس', ar: 'كرسي مكتب', type: 'Mesh', colors: ['Black', 'Grey'], sizes: ['Standard'] },
  { cat: 'Office', en: 'Filing Cabinet', ckb: 'کابینێتی فایل', ar: 'خزانة ملفات', type: 'Metal', colors: ['White', 'Grey'], sizes: ['3-drawer'] },
  { cat: 'Living', en: 'Sectional Sofa', ckb: 'سۆفای بەش بەش', ar: 'كنبة زاوية', type: 'Fabric', colors: ['Grey', 'Beige', 'Blue'], sizes: ['L-shape', 'U-shape'] },
  { cat: 'Living', en: 'Ottoman', ckb: 'کورسیی پێ', ar: 'عثماني', type: 'Velvet', colors: ['Green', 'Cream'], sizes: ['60x60'] },
  { cat: 'Living', en: 'Console Table', ckb: 'مێزی کۆنسۆڵ', ar: 'طاولة كونسول', type: 'Marble', colors: ['White', 'Black'], sizes: ['120x35'] },
  { cat: 'Dining', en: 'Dining Table', ckb: 'مێزی خواردن', ar: 'طاولة طعام', type: 'Wood', colors: ['Oak', 'Walnut', 'White'], sizes: ['140cm', '180cm', '200cm'] },
  { cat: 'Dining', en: 'Dining Chair', ckb: 'کورسیی خواردن', ar: 'كرسي طعام', type: 'Wood', colors: ['Natural', 'Black', 'White'], sizes: ['Standard'] },
  { cat: 'Dining', en: 'Bar Stool', ckb: 'کورسیی بار', ar: 'كرسي بار', type: 'Metal', colors: ['Black', 'Brass'], sizes: ['65cm', '75cm'] },
];

function packSummary(en: string, ckb: string, ar: string) {
  return JSON.stringify({ en, ckb, ar });
}

function sku() {
  return `LC-${randomBytes(4).toString('hex').toUpperCase()}`;
}

function pick<T>(arr: T[], i: number) {
  return arr[i % arr.length];
}

function priceBand(i: number) {
  const retail = 45000 + ((i * 17359) % 680000);
  const wholesale = Math.round(retail * 0.82);
  const divider = Math.round(retail * 0.72);
  const paid = Math.round(retail * 1.12);
  return { retail, wholesale, divider, paid };
}

async function makeLocalProductImage(opts: {
  sellerId: string;
  stem: string;
  title: string;
  category: string;
  bg: string;
  variant: number;
}): Promise<string> {
  const { sellerId, stem, title, category, bg, variant } = opts;
  const shade = variant === 0 ? bg : variant === 1 ? '#2A2A2A' : '#F4F1EC';
  const fg = variant === 2 ? '#1A1A1A' : '#FFFFFF';
  const safeTitle = title.replace(/[<>&]/g, '').slice(0, 42);
  const svg = `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="1200" viewBox="0 0 1200 1200">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${shade}"/>
      <stop offset="100%" stop-color="${bg}"/>
    </linearGradient>
  </defs>
  <rect width="1200" height="1200" fill="url(#g)"/>
  <rect x="80" y="80" width="1040" height="1040" rx="48" fill="none" stroke="${fg}" stroke-opacity="0.25" stroke-width="4"/>
  <text x="600" y="480" text-anchor="middle" font-family="Arial, sans-serif" font-size="42" fill="${fg}" opacity="0.9">${category}</text>
  <text x="600" y="580" text-anchor="middle" font-family="Arial, sans-serif" font-size="56" font-weight="700" fill="${fg}">${safeTitle}</text>
  <text x="600" y="680" text-anchor="middle" font-family="Arial, sans-serif" font-size="28" fill="${fg}" opacity="0.7">Lani Center</text>
</svg>`;
  const buf = await sharp(Buffer.from(svg)).jpeg({ quality: 88, mozjpeg: true }).toBuffer();
  const saved = await saveOptimizedUpload(buf, 'products', stem, sellerId);
  return saved.publicUrl;
}

async function resolveSellerId() {
  const fromEnv = String(process.env.STOREFRONT_ORG_ID || '').trim();
  if (fromEnv) {
    const org = await prisma.seller.findFirst({
      where: { id: fromEnv, isActive: true },
      select: { id: true, name: true },
    });
    if (org) return org;
  }
  const named = await prisma.seller.findFirst({
    where: {
      isActive: true,
      OR: [
        { name: { equals: 'Lani Center', mode: 'insensitive' } },
        { name: { contains: 'Lani', mode: 'insensitive' } },
        { name: { contains: 'سانا', mode: 'insensitive' } },
      ],
    },
    select: { id: true, name: true },
    orderBy: { createdAt: 'asc' },
  });
  if (named) return named;
  return prisma.seller.findFirst({
    where: { isActive: true },
    select: { id: true, name: true },
    orderBy: { createdAt: 'asc' },
  });
}

async function wipeCatalog(sellerId: string) {
  const products = await prisma.product.findMany({
    where: { sellerId },
    select: { id: true, image: true, images: true },
  });
  const ids = products.map((p) => p.id);
  const media: string[] = [];
  for (const p of products) {
    if (p.image) media.push(p.image);
    if (Array.isArray(p.images)) {
      for (const u of p.images as string[]) media.push(String(u));
    }
  }

  if (ids.length) {
    await prisma.productReview.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.cartItem.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.wishlistItem.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.orderLine.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.product.deleteMany({ where: { sellerId } });
  }

  await unlinkPublicUploads(media, sellerId);

  for (let pass = 0; pass < 8; pass++) {
    const cats = await prisma.category.findMany({
      where: { sellerId },
      select: { id: true, parentId: true },
    });
    if (!cats.length) break;
    const parents = new Set(cats.map((c) => c.parentId).filter(Boolean));
    const leaves = cats.filter((c) => !parents.has(c.id));
    const toDelete = leaves.length ? leaves : cats;
    await prisma.category.deleteMany({
      where: { id: { in: toDelete.map((c) => c.id) }, sellerId },
    });
  }

  console.log(`Wiped ${ids.length} products (+ ${media.length} image refs) and categories.`);
}

async function main() {
  const seller = await resolveSellerId();
  if (!seller) {
    console.error('No active seller found.');
    process.exit(1);
  }
  console.log(`Seller: ${seller.name} (${seller.id})`);

  await wipeCatalog(seller.id);

  for (const c of CATEGORIES) {
    await prisma.category.create({
      data: {
        nameEn: c.nameEn,
        nameCkb: c.nameCkb,
        nameAr: c.nameAr,
        sellerId: seller.id,
      },
    });
    console.log(`  + category ${c.nameEn}`);
  }

  const brand = seller.name || 'Lani Center';

  for (let i = 0; i < 100; i++) {
    const t = TEMPLATES[i % TEMPLATES.length];
    const catMeta = CATEGORIES.find((c) => c.key === t.cat) || CATEGORIES[0];
    const color = pick(t.colors, i);
    const size = pick(t.sizes, Math.floor(i / 3));
    const variant = Math.floor(i / TEMPLATES.length) + 1;
    const nameEn = `${color} ${t.en}${variant > 1 ? ` ${variant}` : ''}`;
    const nameCkb = `${t.ckb} — ${color}${variant > 1 ? ` ${variant}` : ''}`;
    const nameAr = `${t.ar} ${color}${variant > 1 ? ` ${variant}` : ''}`;
    const summaryEn = `${nameEn} for modern homes. ${t.type} finish, size ${size}.`;
    const summaryCkb = `${nameCkb}. کوالێتی بەرز بۆ ماڵی مۆدێرن. قەبارە: ${size}.`;
    const summaryAr = `${nameAr}. جودة عالية للمنازل العصرية. المقاس: ${size}.`;
    const { retail, wholesale, divider, paid } = priceBand(i);
    const productSku = sku();

    const gallery: string[] = [];
    for (let g = 0; g < 3; g++) {
      const url = await makeLocalProductImage({
        sellerId: seller.id,
        stem: `${productSku}-${g + 1}`,
        title: nameEn,
        category: catMeta.nameEn,
        bg: catMeta.color,
        variant: g,
      });
      gallery.push(url);
    }

    await prisma.product.create({
      data: {
        sku: productSku,
        barcode: `LC${String(100000 + i)}`,
        nameEn,
        nameCkb,
        nameAr,
        category: catMeta.nameEn,
        brand,
        colors: color,
        productType: t.type,
        size,
        summary: packSummary(summaryEn, summaryCkb, summaryAr),
        paidPriceUsd: paid,
        wholesalePriceUsd: wholesale,
        retailPriceUsd: retail,
        dividerPriceUsd: divider,
        costPriceUsd: wholesale,
        basePriceUsd: retail,
        wholesaleMoq: 5,
        dividerMoq: 20,
        isAvailable: true,
        stockSuly: 10 + (i % 90),
        stockErbil: 0,
        stockReserved: 0,
        image: gallery[0],
        images: gallery,
        sellerId: seller.id,
        searchDocument: [nameEn, nameCkb, nameAr, catMeta.nameEn, color, t.type, size, brand]
          .join(' ')
          .toLowerCase(),
      },
    });

    if ((i + 1) % 10 === 0) console.log(`  + products ${i + 1}/100`);
  }

  const pc = await prisma.product.count({ where: { sellerId: seller.id } });
  const cc = await prisma.category.count({ where: { sellerId: seller.id } });
  console.log(`Done. ${pc} products, ${cc} categories (local /uploads gallery ×3).`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
