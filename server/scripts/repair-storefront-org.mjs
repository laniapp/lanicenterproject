import { PrismaClient } from '@prisma/client';

const ORG = process.env.STOREFRONT_ORG_ID || 'c2a05198-4f1c-4400-82f3-f627d3377f72';
const p = new PrismaClient();

async function main() {
  let s = await p.seller.findFirst({ where: { id: ORG } });
  if (!s) s = await p.seller.findFirst({ where: { isActive: true }, orderBy: { createdAt: 'asc' } });
  if (!s) {
    const fromProduct = await p.product.findFirst({
      where: { sellerId: { not: null }, isAvailable: true },
      select: { sellerId: true },
    });
    if (fromProduct?.sellerId) {
      s = await p.seller.findFirst({ where: { id: fromProduct.sellerId } });
    }
  }
  if (!s) {
    s = await p.seller.create({
      data: {
        id: ORG,
        name: 'Lani Center',
        phone: '+9647500000000',
        isActive: true,
      },
    });
    console.log('created', s.id);
  } else if (!s.isActive) {
    s = await p.seller.update({ where: { id: s.id }, data: { isActive: true } });
    console.log('reactivated', s.id);
  } else {
    console.log('ok', s.id, s.name);
  }
  const avail = await p.product.count({ where: { isAvailable: true } });
  console.log('availableProducts', avail);
  console.log('STOREFRONT_ORG_ID', s.id);
}

main()
  .catch((e) => {
    console.error('FAIL', e.message);
    process.exit(1);
  })
  .finally(async () => {
    await p.$disconnect();
  });
