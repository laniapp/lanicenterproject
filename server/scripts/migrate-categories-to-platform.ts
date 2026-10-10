/**
 * Migrate seller-scoped categories → platform-owned (sellerId = null).
 * 1) Prefer Lani Center / STOREFRONT_ORG (also matches pre-Lani ناوەندی سانا rows) as source tree
 * 2) Remap other sellers' products onto source categories by slug/name
 * 3) Delete non-source category rows
 * 4) Null out sellerId on remaining (platform) tree
 *
 * Run BEFORE prisma unique(slug) if duplicates still exist; safe to re-run.
 */
import { prisma } from '../src/db.js';

async function resolveSourceSellerId(): Promise<string | null> {
  const fromEnv = String(process.env.STOREFRONT_ORG_ID || '').trim();
  if (fromEnv) {
    const org = await prisma.seller.findFirst({ where: { id: fromEnv }, select: { id: true } });
    if (org) return org.id;
  }
  const named = await prisma.seller.findFirst({
    where: {
      OR: [
        { name: { contains: 'سانا', mode: 'insensitive' } },
        { name: { equals: 'Lani Center', mode: 'insensitive' } },
        { name: { contains: 'Lani', mode: 'insensitive' } }
      ]
    },
    select: { id: true },
    orderBy: { createdAt: 'asc' }
  });
  if (named) return named.id;

  // Seller with the most categories
  const rows = await prisma.$queryRawUnsafe<Array<{ sellerId: string; c: bigint }>>(
    `SELECT "sellerId", COUNT(*)::bigint AS c FROM categories WHERE "sellerId" IS NOT NULL GROUP BY "sellerId" ORDER BY c DESC LIMIT 1`
  );
  return rows[0]?.sellerId || null;
}

async function main() {
  // Allow null sellerId
  await prisma.$executeRawUnsafe(
    `ALTER TABLE categories ALTER COLUMN "sellerId" DROP NOT NULL`
  );

  const sourceId = await resolveSourceSellerId();
  if (!sourceId) {
    console.log('[migrate] no source seller — seeding empty platform tree later');
    await prisma.$disconnect();
    return;
  }
  console.log('[migrate] source seller', sourceId);

  const sourceCats = await prisma.category.findMany({
    where: { sellerId: sourceId },
    select: { id: true, slug: true, nameEn: true, nameCkb: true, nameAr: true }
  });

  const bySlug = new Map<string, string>();
  const byName = new Map<string, string>();
  for (const c of sourceCats) {
    if (c.slug) bySlug.set(c.slug.toLowerCase(), c.id);
    for (const n of [c.nameEn, c.nameCkb, c.nameAr]) {
      const k = String(n || '')
        .trim()
        .toLowerCase();
      if (k && !byName.has(k)) byName.set(k, c.id);
    }
  }

  const otherCats = await prisma.category.findMany({
    where: {
      AND: [{ sellerId: { not: null } }, { sellerId: { not: sourceId } }]
    },
    select: { id: true, slug: true, nameEn: true, nameCkb: true, nameAr: true, sellerId: true }
  });

  let remapped = 0;
  for (const c of otherCats) {
    const target =
      bySlug.get(String(c.slug || '').toLowerCase()) ||
      byName.get(String(c.nameEn || '').trim().toLowerCase()) ||
      byName.get(String(c.nameCkb || '').trim().toLowerCase()) ||
      byName.get(String(c.nameAr || '').trim().toLowerCase()) ||
      null;
    if (!target) continue;
    const r = await prisma.product.updateMany({
      where: { categoryId: c.id },
      data: { categoryId: target }
    });
    remapped += r.count;
  }
  console.log('[migrate] products remapped', remapped);

  // Move attribute defs from duplicate leaves onto platform leaf when missing
  for (const c of otherCats) {
    const target =
      bySlug.get(String(c.slug || '').toLowerCase()) ||
      byName.get(String(c.nameEn || '').trim().toLowerCase()) ||
      null;
    if (!target || target === c.id) continue;
    const attrs = await (prisma as any).categoryAttribute.findMany({
      where: { categoryId: c.id }
    });
    for (const a of attrs) {
      const exists = await (prisma as any).categoryAttribute.findFirst({
        where: { categoryId: target, attributeName: a.attributeName }
      });
      if (exists) {
        await (prisma as any).productAttributeValue.updateMany({
          where: { attributeId: a.id },
          data: { attributeId: exists.id }
        });
        await (prisma as any).categoryAttribute.delete({ where: { id: a.id } });
      } else {
        await (prisma as any).categoryAttribute.update({
          where: { id: a.id },
          data: { categoryId: target }
        });
      }
    }
  }

  // Delete non-source categories (closure cascades / restrict children — delete deepest first)
  const toDelete = otherCats.map((c) => c.id);
  if (toDelete.length) {
    await (prisma as any).categoryClosure.deleteMany({
      where: {
        OR: [
          { ancestorId: { in: toDelete } },
          { descendantId: { in: toDelete } }
        ]
      }
    });
    // Null product FKs that still point at doomed cats
    await prisma.product.updateMany({
      where: { categoryId: { in: toDelete } },
      data: { categoryId: null }
    });
    for (const id of toDelete) {
      try {
        await prisma.category.delete({ where: { id } });
      } catch (e: any) {
        console.warn('[migrate] delete failed', id, e?.message);
      }
    }
  }
  console.log('[migrate] deleted other seller categories', toDelete.length);

  // Promote source tree to platform
  const promoted = await prisma.category.updateMany({
    where: { sellerId: sourceId },
    data: { sellerId: null }
  });
  console.log('[migrate] promoted to platform', promoted.count);

  // Drop old unique if present; add slug unique
  await prisma.$executeRawUnsafe(
    `DROP INDEX IF EXISTS "categories_sellerId_slug_key"`
  );
  await prisma.$executeRawUnsafe(
    `CREATE UNIQUE INDEX IF NOT EXISTS "categories_slug_key" ON categories (slug)`
  );

  await prisma.$disconnect();
  console.log('[migrate] done');
}

main().catch(async (e) => {
  console.error(e);
  await prisma.$disconnect();
  process.exit(1);
});
