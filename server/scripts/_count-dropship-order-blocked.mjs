/**
 * Count dropship products blocked from hard delete by order_lines FK.
 * Run on Linux: node scripts/_count-dropship-order-blocked.mjs
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const seller = await prisma.seller.findFirst({
    where: { name: 'Lani Dropship' },
    select: { id: true },
  });
  if (!seller) {
    console.log(JSON.stringify({ error: 'Lani Dropship seller not found' }));
    process.exit(1);
  }
  const where = { sellerId: seller.id, fulfillmentMode: 'DROPSHIP' };
  const dropship = await prisma.product.count({ where });
  const blocked = await prisma.product.count({
    where: {
      ...where,
      orderLines: { some: {} },
    },
  });
  console.log(JSON.stringify({ dropship, blocked, deletable: dropship - blocked }, null, 2));
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
