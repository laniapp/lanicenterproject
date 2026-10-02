/**
 * Wipe seller products + categories, then seed 100 furniture products
 * with matching Unsplash images and multilingual category rows.
 *
 *   node scripts/seed-100-catalog.mjs
 */
import 'dotenv/config';
import { createHash, randomBytes } from 'crypto';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const CATEGORIES = [
  { key: 'Furniture', nameEn: 'Furniture', nameCkb: 'کەلوپەلی ماڵ', nameAr: 'أثاث' },
  { key: 'Lighting', nameEn: 'Lighting', nameCkb: 'ڕووناکی', nameAr: 'إضاءة' },
  { key: 'Bedroom', nameEn: 'Bedroom', nameCkb: 'ژووری خەوتن', nameAr: 'غرفة نوم' },
  { key: 'Storage', nameEn: 'Storage', nameCkb: 'کۆگا', nameAr: 'تخزين' },
  { key: 'Decor', nameEn: 'Decor', nameCkb: 'ڕازاندنەوە', nameAr: 'ديكور' },
  { key: 'Office', nameEn: 'Office', nameCkb: 'ئۆفیس', nameAr: 'مكتب' },
  { key: 'Living', nameEn: 'Living Room', nameCkb: 'ژووری دانیشتن', nameAr: 'غرفة معيشة' },
  { key: 'Dining', nameEn: 'Dining', nameCkb: 'ژووری خواردن', nameAr: 'طعام' },
];

/** Curated Unsplash furniture photos by category (stable photo IDs). */
const IMAGES = {
  Furniture: [
    'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=900&q=80',
    'https://images.unsplash.com/photo-1503602642458-232111445657?w=900&q=80',
    'https://images.unsplash.com/photo-1533090481720-856c6e3c1fdc?w=900&q=80',
    'https://images.unsplash.com/photo-1595428774223-ef52624120d2?w=900&q=80',
    'https://images.unsplash.com/photo-1567538096630-e0c55bd6374c?w=900&q=80',
    'https://images.unsplash.com/photo-1493663284031-b7e3aefcae8e?w=900&q=80',
    'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=900&q=80',
    'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=900&q=80',
  ],
  Lighting: [
    'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?w=900&q=80',
    'https://images.unsplash.com/photo-1513506003901-1e6a229e2d15?w=900&q=80',
    'https://images.unsplash.com/photo-1524484483549-e182b8d0d0e6?w=900&q=80',
    'https://images.unsplash.com/photo-1543198126-a8ad8e47fb22?w=900&q=80',
    'https://images.unsplash.com/photo-1519710164239-da123dc03ef4?w=900&q=80',
  ],
  Bedroom: [
    'https://images.unsplash.com/photo-1505693416388-ac5ce068fe85?w=900&q=80',
    'https://images.unsplash.com/photo-1616594039964-ae9021a400a0?w=900&q=80',
    'https://images.unsplash.com/photo-1631049307264-da0ec9d70304?w=900&q=80',
    'https://images.unsplash.com/photo-1522771739844-6a9f6d5f14af?w=900&q=80',
    'https://images.unsplash.com/photo-1505691938895-1758d7feb511?w=900&q=80',
  ],
  Storage: [
    'https://images.unsplash.com/photo-1594620302200-9a762244a156?w=900&q=80',
    'https://images.unsplash.com/photo-1595428774223-ef52624120d2?w=900&q=80',
    'https://images.unsplash.com/photo-1558997519-83ea9252edf8?w=900&q=80',
    'https://images.unsplash.com/photo-1594026112284-02bb6f3352fe?w=900&q=80',
  ],
  Decor: [
    'https://images.unsplash.com/photo-1618220179428-22790b461013?w=900&q=80',
    'https://images.unsplash.com/photo-1600166898405-da9535204843?w=900&q=80',
    'https://images.unsplash.com/photo-1584589167171-541ce1890d71?w=900&q=80',
    'https://images.unsplash.com/photo-1513519245088-0e12902e35ca?w=900&q=80',
    'https://images.unsplash.com/photo-1578500494198-246f612d3b3d?w=900&q=80',
  ],
  Office: [
    'https://images.unsplash.com/photo-1518455027359-f3f8164ba6bd?w=900&q=80',
    'https://images.unsplash.com/photo-1593062096033-9a002e6c6a8c?w=900&q=80',
    'https://images.unsplash.com/photo-1497366216548-37526070297c?w=900&q=80',
    'https://images.unsplash.com/photo-1524758631624-e2822e304c36?w=900&q=80',
  ],
  Living: [
    'https://images.unsplash.com/photo-1616486338812-3dadae4b4ace?w=900&q=80',
    'https://images.unsplash.com/photo-1618221195710-dd6b41faaea6?w=900&q=80',
    'https://images.unsplash.com/photo-1600210492486-724fe5c67fb0?w=900&q=80',
    'https://images.unsplash.com/photo-1560448204-e02f11c3d0e2?w=900&q=80',
  ],
  Dining: [
    'https://images.unsplash.com/photo-1617806118233-18e1de247200?w=900&q=80',
    'https://images.unsplash.com/photo-1615066390971-03e4e1c36ddf?w=900&q=80',
    'https://images.unsplash.com/photo-1595428774223-ef52624120d2?w=900&q=80',
    'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=900&q=80',
  ],
};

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

function packSummary(en, ckb, ar) {
  return JSON.stringify({ en, ckb, ar });
}

function sku() {
  return `P-${randomBytes(4).toString('hex').toUpperCase()}`;
}

function pick(arr, i) {
  return arr[i % arr.length];
}

function priceBand(i) {
  const retail = 45000 + ((i * 17359) % 680000);
  const wholesale = Math.round(retail * 0.82);
  const divider = Math.round(retail * 0.72);
  const paid = Math.round(retail * 1.12);
  return { retail, wholesale, divider, paid };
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

async function wipeCatalog(sellerId) {
  const products = await prisma.product.findMany({
    where: { sellerId },
    select: { id: true },
  });
  const ids = products.map((p) => p.id);
  if (ids.length) {
    await prisma.productReview.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.cartItem.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.wishlistItem.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.orderLine.deleteMany({ where: { productId: { in: ids } } }).catch(() => {});
    await prisma.product.deleteMany({ where: { sellerId } });
  }

  // deepest children first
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

  console.log(`Wiped ${ids.length} products and categories for seller.`);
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
  const rows = [];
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
    const imgs = IMAGES[t.cat] || IMAGES.Furniture;
    const image = pick(imgs, i);

    rows.push({
      sku: sku(),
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
      image,
      images: [image],
      sellerId: seller.id,
      searchDocument: [nameEn, nameCkb, nameAr, catMeta.nameEn, color, t.type, size, brand]
        .join(' ')
        .toLowerCase(),
    });
  }

  // create in batches
  const batch = 25;
  for (let i = 0; i < rows.length; i += batch) {
    const chunk = rows.slice(i, i + batch);
    await prisma.product.createMany({ data: chunk });
    console.log(`  + products ${i + 1}–${i + chunk.length}`);
  }

  const pc = await prisma.product.count({ where: { sellerId: seller.id } });
  const cc = await prisma.category.count({ where: { sellerId: seller.id } });
  console.log(`Done. ${pc} products, ${cc} categories.`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
