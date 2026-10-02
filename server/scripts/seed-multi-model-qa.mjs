/**
 * Seed one rich multi-model QA product for customer PDP / cart testing.
 *
 * 6 models × 3 colors × 2 sizes = 36 SKUs
 * Every SKU has its own price; every model×color has its own image.
 *
 * Usage (from server/):
 *   node scripts/seed-multi-model-qa.mjs
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const BARCODE = 'LC-QA-MULTI-MODEL-01';
const SKU_PREFIX = 'QA-MM';

const MODELS = [
  {
    key: 'Aurora',
    en: 'Aurora Lounge',
    ckb: 'ئۆرۆرا لاونج',
    ar: 'أورورا لاونج',
    sizes: ['S', 'M'],
    basePrice: 180000,
  },
  {
    key: 'Nordic',
    en: 'Nordic Chair',
    ckb: 'کورسیی نۆردیک',
    ar: 'كرسي نورديك',
    sizes: ['40', '42'],
    basePrice: 220000,
  },
  {
    key: 'Velvet',
    en: 'Velvet Sofa',
    ckb: 'سۆفای ڤێڵڤێت',
    ar: 'كنبة مخمل',
    sizes: ['2-seater', '3-seater'],
    basePrice: 450000,
  },
  {
    key: 'Studio',
    en: 'Studio Desk',
    ckb: 'مێزی ستۆدیۆ',
    ar: 'مكتب ستوديو',
    sizes: ['120cm', '140cm'],
    basePrice: 310000,
  },
  {
    key: 'Luxe',
    en: 'Luxe Lamp',
    ckb: 'چرای لوکس',
    ar: 'مصباح لوكس',
    // Distinct from Studio desk widths so color+size never collide.
    sizes: ['H120', 'H160'],
    basePrice: 95000,
  },
  {
    key: 'Canyon',
    en: 'Canyon Rug',
    ckb: 'فەرشی کانیۆن',
    ar: 'سجادة كانيون',
    sizes: ['160x230', '200x300'],
    basePrice: 275000,
  },
];

/** Three colors per model — distinct Unsplash image per model×color. */
const COLORS = [
  {
    slug: 'red',
    nameEn: 'Red',
    nameCkb: 'سور',
    nameAr: 'أحمر',
    hex: '#DC2626',
    priceDelta: 0,
  },
  {
    slug: 'blue',
    nameEn: 'Blue',
    nameCkb: 'شین',
    nameAr: 'أزرق',
    hex: '#2563EB',
    priceDelta: 12000,
  },
  {
    slug: 'black',
    nameEn: 'Black',
    nameCkb: 'ڕەش',
    nameAr: 'أسود',
    hex: '#111827',
    priceDelta: 25000,
  },
];

/** 18 unique images (6 models × 3 colors). */
const IMAGES = {
  Aurora: {
    Red: 'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1567538096630-e0c55bd6374c?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1592078615290-033ee584e267?w=900&q=80',
  },
  Nordic: {
    Red: 'https://images.unsplash.com/photo-1503602642458-232111445657?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1580480055273-228ff5388ef8?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1519947486511-4744801bf0e5?w=900&q=80',
  },
  Velvet: {
    Red: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1493666438817-866a91353ca9?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=900&q=80',
  },
  Studio: {
    Red: 'https://images.unsplash.com/photo-1518455027359-f3f8164ba6bd?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1593062096033-9a2c725b3625?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1611269154421-4e27233ac5c7?w=900&q=80',
  },
  Luxe: {
    Red: 'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1513506003901-1e6a229e2d15?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1543198126-a87adbfc7e3f?w=900&q=80',
  },
  Canyon: {
    Red: 'https://images.unsplash.com/photo-1600166898405-da9535204843?w=900&q=80',
    Blue: 'https://images.unsplash.com/photo-1603915796816-2b5e800c1c0b?w=900&q=80',
    Black: 'https://images.unsplash.com/photo-1616486338812-3dadae4b4ace?w=900&q=80',
  },
};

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

function buildRows() {
  const rows = [];
  let n = 0;
  for (const model of MODELS) {
    for (const color of COLORS) {
      const imageUrl = IMAGES[model.key][color.nameEn];
      model.sizes.forEach((size, sizeIdx) => {
        n += 1;
        const retail =
          model.basePrice + color.priceDelta + sizeIdx * 18000 + n * 500;
        const wholesale = Math.round(retail * 0.85);
        const divider = Math.round(retail * 0.75);
        const sku = `${SKU_PREFIX}-${model.key.toUpperCase()}-${color.slug.toUpperCase()}-${size
          .replace(/\s+/g, '')
          .toUpperCase()}`;
        rows.push({
          sku,
          attributes: {
            Model: model.key,
            Color: color.nameEn,
            Size: size,
          },
          titleEn: `${model.en} · ${color.nameEn} · ${size}`,
          titleCkb: `${model.ckb} · ${color.nameCkb} · ${size}`,
          titleAr: `${model.ar} · ${color.nameAr} · ${size}`,
          description: `QA SKU for ${model.en} in ${color.nameEn}, size ${size}.`,
          customText: `Model ${model.key}`,
          imageUrl,
          retailPrice: retail,
          wholesalePrice: wholesale,
          dividerPrice: divider,
          priceTiers: [
            { moq: 1, price: retail },
            { moq: 5, price: Math.round(retail * 0.92) },
            { moq: 20, price: Math.round(retail * 0.85) },
          ],
          stock: 8 + (n % 17),
          isAvailable: true,
        });
      });
    }
  }
  return rows;
}

async function main() {
  const seller = await resolveSellerId();
  if (!seller) {
    console.error('No active seller found.');
    process.exit(1);
  }
  console.log(`Seller: ${seller.name} (${seller.id})`);

  const rows = buildRows();
  const allSizes = [...new Set(MODELS.flatMap((m) => m.sizes))];
  const hero = IMAGES.Velvet.Blue;
  const gallery = [
    hero,
    IMAGES.Aurora.Red,
    IMAGES.Nordic.Black,
    IMAGES.Studio.Blue,
    IMAGES.Luxe.Red,
  ];

  // Remove previous QA product (cascade deletes variants).
  const old = await prisma.product.findFirst({
    where: { barcode: BARCODE },
    select: { id: true },
  });
  if (old) {
    await prisma.product.delete({ where: { id: old.id } });
    console.log('Removed previous QA multi-model product.');
  }
  // Also clear any leftover SKUs from a partial run.
  await prisma.productVariant.deleteMany({
    where: { sku: { startsWith: `${SKU_PREFIX}-` } },
  });

  const product = await prisma.product.create({
    data: {
      nameEn: 'QA Multi-Model Home Set',
      nameCkb: 'سێتی ماڵی فرە-مۆدێل (تاقیکردنەوە)',
      nameAr: 'طقم منزلي متعدد الموديلات (اختبار)',
      category: 'Furniture',
      brand: 'Lani QA',
      colors: COLORS.map((c) => c.nameEn).join(','),
      colorOptions: COLORS.map((c) => ({
        slug: c.slug,
        nameEn: c.nameEn,
        nameCkb: c.nameCkb,
        nameAr: c.nameAr,
        hex: c.hex,
        imageUrl: IMAGES.Velvet[c.nameEn],
      })),
      productType: 'Mixed',
      productModel: 'QA-6-MODELS',
      size: allSizes.join(','),
      attributeOptions: {
        Model: MODELS.map((m) => m.key),
        Color: COLORS.map((c) => c.nameEn),
        Size: allSizes,
      },
      summary:
        'QA product: 6 models, each with 3 colors (unique images) and 2 sizes, every SKU priced differently. Use to verify model strip, color/size filters, multi-qty sheet, cart lines, and checkout stock.',
      wholesaleMoq: 5,
      dividerMoq: 20,
      priceTiers: [
        { moq: 1, price: 180000 },
        { moq: 5, price: 165000 },
        { moq: 20, price: 150000 },
      ],
      isAvailable: true,
      image: hero,
      images: gallery,
      condition: 'NEW',
      listPrice: 520000,
      salePrice: null,
      laniChoice: true,
      fastShipHours: 24,
      sampleAvailable: true,
      soldCount: 12,
      inTheBox: 'Product + care card',
      warrantyText: '12 months Lani warranty',
      barcode: BARCODE,
      costPrice: 90000,
      sellerId: seller.id,
      searchDocument:
        'qa multi-model home set aurora nordic velvet studio luxe canyon red blue black sizes furniture test',
      variants: {
        create: rows,
      },
    },
    include: { variants: true },
  });

  console.log(`Created product ${product.id}`);
  console.log(`  name: ${product.nameEn}`);
  console.log(`  variants: ${product.variants.length}`);
  console.log('  models:');
  for (const m of MODELS) {
    const count = product.variants.filter(
      (v) => v.attributes?.Model === m.key
    ).length;
    console.log(`    - ${m.key}: ${count} SKUs`);
  }
  console.log('\nOpen in app / search: "QA Multi-Model"');
  console.log(`API: /api/storefront/products/${product.id}`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
