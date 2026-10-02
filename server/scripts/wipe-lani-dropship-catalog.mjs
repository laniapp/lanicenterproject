/**
 * Remove all DROPSHIP products for the Lani Dropship seller (prep for diverse re-seed).
 *
 *   node scripts/wipe-lani-dropship-catalog.mjs
 *   APPLY=1 node scripts/wipe-lani-dropship-catalog.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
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
  const count = await prisma.product.count({ where });
  console.log(JSON.stringify({ mode: APPLY ? 'APPLY' : 'DRY_RUN', sellerId: seller.id, dropship: count }, null, 2));

  if (!APPLY || count === 0) {
    if (!APPLY) console.log('Set APPLY=1 to delete dropship catalog for re-seed.');
    return;
  }

  const ids = (await prisma.product.findMany({ where, select: { id: true } })).map((r) => r.id);
  const blockedRows = await prisma.orderLine.findMany({
    where: { productId: { in: ids } },
    select: { productId: true },
    distinct: ['productId'],
  });
  const blocked = new Set(blockedRows.map((r) => r.productId));
  const deletable = ids.filter((id) => !blocked.has(id));

  if (blocked.size > 0) {
    const parked = await prisma.product.updateMany({
      where: { id: { in: [...blocked] } },
      data: { isAvailable: false },
    });
    console.log(JSON.stringify({ parkedOrderHistory: parked.count }, null, 2));
  }

  let deleted = 0;
  const chunk = 200;
  for (let i = 0; i < deletable.length; i += chunk) {
    const batch = deletable.slice(i, i + chunk);
    await prisma.cartItem.deleteMany({ where: { productId: { in: batch } } });
    await prisma.wishlistItem.deleteMany({ where: { productId: { in: batch } } });
    try {
      await prisma.productInsightEvent.deleteMany({ where: { productId: { in: batch } } });
    } catch {
      /* optional */
    }
    const res = await prisma.product.deleteMany({ where: { id: { in: batch } } });
    deleted += res.count;
    console.log(`deleted ${deleted}/${deletable.length}`);
  }
  console.log(
    JSON.stringify(
      {
        deleted,
        parkedOrderHistory: blocked.size,
        remaining: await prisma.product.count({ where }),
      },
      null,
      2,
    ),
  );
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
