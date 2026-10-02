/**
 * Seed the standard category tree for one or all sellers.
 *
 * Usage:
 *   npx tsx scripts/seed-standard-categories.ts
 *   npx tsx scripts/seed-standard-categories.ts --seller=<sellerId>
 *   STOREFRONT_ORG_ID=... npx tsx scripts/seed-standard-categories.ts --storefront
 */
import { prisma } from '../src/db.js';
import {
  ensureSellerTaxonomy,
  seedStandardCategoriesForSeller
} from '../src/services/categoryTaxonomy.js';

async function resolveTargets(): Promise<string[]> {
  const args = process.argv.slice(2);
  const sellerArg = args.find((a) => a.startsWith('--seller='));
  if (sellerArg) {
    return [sellerArg.split('=')[1].trim()].filter(Boolean);
  }
  if (args.includes('--storefront')) {
    const fromEnv = String(process.env.STOREFRONT_ORG_ID || '').trim();
    if (fromEnv) return [fromEnv];
    const named = await prisma.seller.findFirst({
      where: {
        isActive: true,
        OR: [
          { name: { equals: 'Lani Center', mode: 'insensitive' } },
          { name: { contains: 'Lani', mode: 'insensitive' } },
          { name: { contains: 'سانا', mode: 'insensitive' } }
        ]
      },
      select: { id: true },
      orderBy: { createdAt: 'asc' }
    });
    if (named) return [named.id];
  }
  const all = await prisma.seller.findMany({
    where: { isActive: true },
    select: { id: true, name: true }
  });
  return all.map((s) => s.id);
}

async function main() {
  const ids = await resolveTargets();
  if (!ids.length) {
    console.error('No sellers found to seed.');
    process.exit(1);
  }

  for (const sellerId of ids) {
    const seller = await prisma.seller.findFirst({
      where: { id: sellerId },
      select: { id: true, name: true }
    });
    if (!seller) {
      console.warn('skip missing', sellerId);
      continue;
    }
    await ensureSellerTaxonomy(sellerId);
    const result = await seedStandardCategoriesForSeller(sellerId);
    const total = await prisma.category.count({ where: { sellerId } });
    console.log(
      `[seed] ${seller.name || seller.id}: created=${result.created} skipped=${result.skipped} total=${total}`
    );
  }

  await prisma.$disconnect();
}

main().catch(async (err) => {
  console.error(err);
  await prisma.$disconnect();
  process.exit(1);
});
