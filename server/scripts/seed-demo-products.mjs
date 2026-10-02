/**
 * Seed 10 demo products with images for storefront testing.
 *
 * Usage (from server/):
 *   node scripts/seed-demo-products.mjs
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const DEMO = [
  {
    sku: 'DEMO-SOFA-01',
    nameEn: 'Modern Velvet Sofa',
    nameCkb: 'سۆفای مۆدێرن',
    nameAr: 'كنبة مخملية حديثة',
    category: 'Furniture',
    brand: 'Lani Center',
    colors: 'Green',
    productType: 'Velvet',
    size: '3-seater',
    summary: 'Comfortable velvet sofa for living rooms.',
    retail: 450000,
    paid: 520000,
    wholesale: 390000,
    divider: 350000,
    stock: 40,
    image: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=800&q=80',
  },
  {
    sku: 'DEMO-CHAIR-02',
    nameEn: 'Oak Dining Chair',
    nameCkb: 'کورسیی خواردن لە دار',
    nameAr: 'كرسي طعام خشبي',
    category: 'Furniture',
    brand: 'Lani Center',
    colors: 'Natural',
    productType: 'Wood',
    size: 'Standard',
    summary: 'Solid oak dining chair with soft seat.',
    retail: 85000,
    paid: 99000,
    wholesale: 72000,
    divider: 65000,
    stock: 120,
    image: 'https://images.unsplash.com/photo-1503602642458-232111445657?w=800&q=80',
  },
  {
    sku: 'DEMO-LAMP-03',
    nameEn: 'Brass Floor Lamp',
    nameCkb: 'چرای زەمینی',
    nameAr: 'مصباح أرضي نحاسي',
    category: 'Lighting',
    brand: 'Lani Center',
    colors: 'Gold',
    productType: 'Metal',
    size: '160cm',
    summary: 'Warm brass floor lamp for reading corners.',
    retail: 125000,
    paid: 145000,
    wholesale: 105000,
    divider: 95000,
    stock: 55,
    image: 'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?w=800&q=80',
  },
  {
    sku: 'DEMO-TABLE-04',
    nameEn: 'Marble Coffee Table',
    nameCkb: 'مێزی قاوە',
    nameAr: 'طاولة قهوة رخامية',
    category: 'Furniture',
    brand: 'Lani Center',
    colors: 'White',
    productType: 'Marble',
    size: '120x60',
    summary: 'Marble top coffee table with metal legs.',
    retail: 280000,
    paid: 320000,
    wholesale: 240000,
    divider: 210000,
    stock: 28,
    image: 'https://images.unsplash.com/photo-1533090481720-856c6e3c1fdc?w=800&q=80',
  },
  {
    sku: 'DEMO-BED-05',
    nameEn: 'Upholstered Bed Frame',
    nameCkb: 'جێگای خەوتن',
    nameAr: 'إطار سرير منجد',
    category: 'Bedroom',
    brand: 'Lani Center',
    colors: 'Beige',
    productType: 'Fabric',
    size: 'King',
    summary: 'Soft upholstered king bed frame.',
    retail: 620000,
    paid: 700000,
    wholesale: 540000,
    divider: 490000,
    stock: 18,
    image: 'https://images.unsplash.com/photo-1505693416388-ac5ce068fe85?w=800&q=80',
  },
  {
    sku: 'DEMO-SHELF-06',
    nameEn: 'Walnut Bookshelf',
    nameCkb: 'ڕەفی کتێب',
    nameAr: 'رف كتب خشبي',
    category: 'Storage',
    brand: 'Lani Center',
    colors: 'Brown',
    productType: 'Wood',
    size: '180x80',
    summary: 'Tall walnut bookshelf with five shelves.',
    retail: 195000,
    paid: 230000,
    wholesale: 165000,
    divider: 150000,
    stock: 35,
    image: 'https://images.unsplash.com/photo-1594620302200-9a762244a156?w=800&q=80',
  },
  {
    sku: 'DEMO-MIRROR-07',
    nameEn: 'Round Wall Mirror',
    nameCkb: 'ئاوێنەی دیوار',
    nameAr: 'مرآة جدارية دائرية',
    category: 'Decor',
    brand: 'Lani Center',
    colors: 'Black',
    productType: 'Glass',
    size: '80cm',
    summary: 'Minimal round mirror with thin frame.',
    retail: 65000,
    paid: 78000,
    wholesale: 55000,
    divider: 48000,
    stock: 90,
    image: 'https://images.unsplash.com/photo-1618220179428-22790b461013?w=800&q=80',
  },
  {
    sku: 'DEMO-RUG-08',
    nameEn: 'Persian Style Rug',
    nameCkb: 'فەرشی ڕۆژهەڵاتی',
    nameAr: 'سجادة شرقية',
    category: 'Decor',
    brand: 'Lani Center',
    colors: 'Red',
    productType: 'Textile',
    size: '200x300',
    summary: 'Soft patterned area rug for living rooms.',
    retail: 310000,
    paid: 360000,
    wholesale: 270000,
    divider: 240000,
    stock: 22,
    image: 'https://images.unsplash.com/photo-1600166898405-da9535204843?w=800&q=80',
  },
  {
    sku: 'DEMO-DESK-09',
    nameEn: 'Minimal Work Desk',
    nameCkb: 'مێزی کار',
    nameAr: 'مكتب عمل بسيط',
    category: 'Office',
    brand: 'Lani Center',
    colors: 'White',
    productType: 'Wood',
    size: '140x70',
    summary: 'Clean work desk with cable tray.',
    retail: 175000,
    paid: 210000,
    wholesale: 148000,
    divider: 135000,
    stock: 48,
    image: 'https://images.unsplash.com/photo-1518455027359-f3f8164ba6bd?w=800&q=80',
  },
  {
    sku: 'DEMO-CABINET-10',
    nameEn: 'Sideboard Cabinet',
    nameCkb: 'کابینێتی لای',
    nameAr: 'خزانة جانبية',
    category: 'Storage',
    brand: 'Lani Center',
    colors: 'Oak',
    productType: 'Wood',
    size: '160x45',
    summary: 'Storage sideboard with soft-close doors.',
    retail: 410000,
    paid: 470000,
    wholesale: 355000,
    divider: 320000,
    stock: 16,
    image: 'https://images.unsplash.com/photo-1595428774223-ef52624120d2?w=800&q=80',
  },
];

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

async function main() {
  const seller = await resolveSellerId();
  if (!seller) {
    console.error('No active seller found. Create a store owner first.');
    process.exit(1);
  }
  console.log(`Seeding into seller: ${seller.name} (${seller.id})`);

  let upserted = 0;
  for (const item of DEMO) {
    const data = {
      sku: item.sku,
      nameEn: item.nameEn,
      nameCkb: item.nameCkb,
      nameAr: item.nameAr,
      category: item.category,
      brand: item.brand,
      colors: item.colors,
      productType: item.productType,
      size: item.size,
      summary: item.summary,
      paidPriceUsd: item.paid,
      wholesalePriceUsd: item.wholesale,
      retailPriceUsd: item.retail,
      dividerPriceUsd: item.divider,
      costPriceUsd: item.wholesale,
      basePriceUsd: item.retail,
      wholesaleMoq: 5,
      dividerMoq: 20,
      isAvailable: true,
      stockSuly: item.stock,
      stockErbil: 0,
      stockReserved: 0,
      image: item.image,
      sellerId: seller.id,
    };

    await prisma.product.upsert({
      where: { sku: item.sku },
      create: data,
      update: data,
    });
    upserted += 1;
    console.log(`  ✓ ${item.sku} — ${item.nameEn}`);
  }

  const total = await prisma.product.count({ where: { sellerId: seller.id } });
  console.log(`Done. Upserted ${upserted} demo products. Seller now has ${total} products.`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
