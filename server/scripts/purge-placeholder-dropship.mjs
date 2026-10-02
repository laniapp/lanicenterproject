/**
 * Delete placeholder/junk dropship rows from the failed fee-only seed
 * (placehold.co images + search-page source URLs).
 *
 * Dry-run (default):
 *   node scripts/purge-placeholder-dropship.mjs
 * Apply:
 *   APPLY=1 node scripts/purge-placeholder-dropship.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = String(process.env.APPLY || '') === '1';
const p = new PrismaClient();

const where = {
  OR: [
    { image: { contains: 'placehold.co' } },
    { image: { contains: 'placehold.com' } },
    {
      AND: [
        { fulfillmentMode: 'DROPSHIP' },
        { isAvailable: false },
        {
          OR: [
            { sourceUrl: { contains: 'wholesale-' } },
            { sourceUrl: { contains: 'SearchText=' } },
            { sourceUrl: { contains: 'search.do?searchkey=' } },
            { sourceUrl: { contains: 'cjdropshipping.com/search' } },
            { sourceUrl: { contains: 'printful.com/custom-products' } },
          ],
        },
      ],
    },
  ],
};

try {
  const match = await p.product.count({ where });
  const keepAvailable = await p.product.count({ where: { isAvailable: true } });
  console.log(
    JSON.stringify(
      { mode: APPLY ? 'APPLY' : 'DRY_RUN', wouldDelete: match, keepAvailable },
      null,
      2,
    ),
  );
  if (!APPLY) {
    console.log('Set APPLY=1 to delete. Aborting.');
    process.exit(0);
  }
  if (match === 0) {
    console.log('Nothing to delete.');
    process.exit(0);
  }

  const ids = (await p.product.findMany({ where, select: { id: true } })).map(
    (r) => r.id,
  );
  const chunk = 300;
  let deleted = 0;
  for (let i = 0; i < ids.length; i += chunk) {
    const batch = ids.slice(i, i + chunk);
    // Soft-safe dependents that may lack cascade
    await p.cartItem.deleteMany({ where: { productId: { in: batch } } });
    await p.wishlistItem.deleteMany({ where: { productId: { in: batch } } });
    try {
      await p.productInsightEvent.deleteMany({
        where: { productId: { in: batch } },
      });
    } catch {
      /* optional model */
    }
    // ProductVariant / attribute values cascade from Product
    const res = await p.product.deleteMany({ where: { id: { in: batch } } });
    deleted += res.count;
    console.log(`deleted ${deleted}/${ids.length}`);
  }
  const remaining = await p.product.count();
  const available = await p.product.count({ where: { isAvailable: true } });
  console.log(JSON.stringify({ deleted, remaining, available }, null, 2));
} catch (e) {
  console.error(e);
  process.exit(1);
} finally {
  await p.$disconnect();
}
