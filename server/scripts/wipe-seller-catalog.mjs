/**
 * Wipe ALL products for a seller by name (after transactional fresh-clean).
 *   SELLER_NAME='ناوەندی لانی' APPLY=1 node scripts/wipe-seller-catalog.mjs
 *   (legacy alias: SELLER_NAME='ناوەندی Lani')
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const NAME = process.env.SELLER_NAME || '';
const prisma = new PrismaClient();

async function main() {
  if (!NAME) {
    console.error('Set SELLER_NAME=...');
    process.exit(1);
  }
  const seller = await prisma.seller.findFirst({
    where: { name: NAME },
    select: { id: true, name: true },
  });
  if (!seller) {
    console.log(JSON.stringify({ error: 'seller not found', NAME }));
    process.exit(1);
  }
  const count = await prisma.product.count({ where: { sellerId: seller.id } });
  console.log(JSON.stringify({ mode: APPLY ? 'APPLY' : 'DRY_RUN', seller, count }, null, 2));
  if (!APPLY || count === 0) return;

  const ids = (await prisma.product.findMany({ where: { sellerId: seller.id }, select: { id: true } })).map(
    (r) => r.id,
  );
  let deleted = 0;
  const chunk = 200;
  for (let i = 0; i < ids.length; i += chunk) {
    const batch = ids.slice(i, i + chunk);
    await prisma.cartItem.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    await prisma.wishlistItem.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    await prisma.productInsightEvent.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    await prisma.productVariant.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    await prisma.productColor.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    await prisma.productAttributeValue.deleteMany({ where: { productId: { in: batch } } }).catch(() => {});
    const res = await prisma.product.deleteMany({ where: { id: { in: batch } } });
    deleted += res.count;
    console.log(`deleted ${deleted}/${ids.length}`);
  }
  console.log(JSON.stringify({ deleted, remaining: await prisma.product.count({ where: { sellerId: seller.id } }) }));
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
