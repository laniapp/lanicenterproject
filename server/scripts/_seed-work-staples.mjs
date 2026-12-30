import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient();
const seller = await prisma.seller.findFirst({ orderBy: { createdAt: 'asc' } });
if (!seller) throw new Error('no seller');
const items = [
  ['Zamzam Water 100ml','ئاو زەمزەم','ماء زمزم',12000,'https://images.unsplash.com/photo-1548839140-29a749e1cf4d?w=800'],
  ['Basmati Rice 5kg','برنجی باسماتی','أرز بسمتي',18500,'https://images.unsplash.com/photo-1586201375761-83865001e31c?w=800'],
  ['Olive Oil 1L','زەیتی زەیتوون','زيت زيتون',22000,'https://images.unsplash.com/photo-1474979266404-7eaacbcd87c5?w=800'],
  ['Tea Box 100','چای','شاي',9000,'https://images.unsplash.com/photo-1564890369478-c89ca6d9cde9?w=800'],
  ['Honey 500g','ھەنگوینی','عسل',15000,'https://images.unsplash.com/photo-1587049352846-4a222e784d38?w=800'],
  ['Dates 1kg','خورما','تمر',11000,'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?w=800'],
];
let n = 0;
for (const [en, ckb, ar, price, image] of items) {
  n += 1;
  const sku = `DEMO-STAPLE-${n}`;
  const existing = await prisma.productVariant.findUnique({ where: { sku } });
  if (existing) { console.log('skip', sku); continue; }
  const p = await prisma.product.create({
    data: {
      nameEn: en,
      nameCkb: ckb,
      nameAr: ar,
      category: 'Grocery',
      brand: 'Lani',
      summary: en,
      image,
      sellerId: seller.id,
      listPrice: price,
      salePrice: price,
      isAvailable: true,
      trackInventory: true,
      variants: {
        create: {
          sku,
          attributes: {},
          retailPrice: price,
          wholesalePrice: Math.round(price * 0.85),
          stock: 50,
          isAvailable: true,
        },
      },
    },
  });
  console.log('created', sku, p.id);
}
console.log('done');
await prisma.$disconnect();
