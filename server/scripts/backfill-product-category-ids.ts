/**
 * Link products that only have a legacy category string to a matching leaf categoryId.
 * Usage: node --import tsx scripts/backfill-product-category-ids.mjs
 * or: npx tsx scripts/backfill-product-category-ids.ts
 */
import { prisma } from '../src/db.js';
import { ensureSellerTaxonomy } from '../src/services/categoryTaxonomy.js';

async function main() {
  const sellers = await prisma.seller.findMany({
    where: { isActive: true },
    select: { id: true, name: true }
  });
  let linked = 0;
  let skipped = 0;

  for (const seller of sellers) {
    await ensureSellerTaxonomy(seller.id);
    const leaves = await (prisma as any).category.findMany({
      where: { sellerId: seller.id, isLeaf: true },
      select: { id: true, nameEn: true, nameCkb: true, nameAr: true }
    });
    const byName = new Map<string, string>();
    for (const c of leaves) {
      for (const n of [c.nameEn, c.nameCkb, c.nameAr]) {
        const key = String(n || '')
          .trim()
          .toLowerCase();
        if (key && !byName.has(key)) byName.set(key, c.id);
      }
    }

    const products = await (prisma as any).product.findMany({
      where: { sellerId: seller.id, categoryId: null },
      select: { id: true, category: true }
    });

    for (const p of products) {
      const key = String(p.category || '')
        .trim()
        .toLowerCase();
      const categoryId = key ? byName.get(key) : null;
      if (!categoryId) {
        skipped += 1;
        continue;
      }
      await (prisma as any).product.update({
        where: { id: p.id },
        data: { categoryId }
      });
      linked += 1;
    }
    console.log(
      `[backfill] ${seller.name || seller.id}: leaves=${leaves.length} linked+=…`
    );
  }

  console.log(`[backfill] done linked=${linked} skipped=${skipped}`);
  await prisma.$disconnect();
}

main().catch(async (err) => {
  console.error(err);
  await prisma.$disconnect();
  process.exit(1);
});
