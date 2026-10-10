/**
 * Backfill en / ckb / ar names + search aliases via free Google Translate.
 *
 * Usage (from server/):
 *   npx tsx scripts/localize-products.ts
 *   npx tsx scripts/localize-products.ts --force --limit=20
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';
import { localizeProductCopy } from '../src/services/productI18n';

const prisma = new PrismaClient();

function arg(name: string, fallback?: string) {
  const hit = process.argv.find((a) => a.startsWith(`--${name}=`));
  if (hit) return hit.slice(name.length + 3);
  if (process.argv.includes(`--${name}`)) return 'true';
  return fallback;
}

async function main() {
  const force = arg('force') === 'true';
  const limit = Math.min(100, Math.max(1, Number(arg('limit', '30')) || 30));

  const seller =
    (await prisma.seller.findFirst({
      where: { isActive: true, OR: [
        { name: { contains: 'lani', mode: 'insensitive' } },
        { name: { contains: 'sana', mode: 'insensitive' } },
      ] },
      select: { id: true, name: true }
    })) ||
    (await prisma.seller.findFirst({
      where: { isActive: true },
      select: { id: true, name: true },
      orderBy: { createdAt: 'asc' }
    }));

  if (!seller) {
    console.error('No seller found');
    process.exit(1);
  }

  console.log(`Localizing for ${seller.name} (${seller.id}), limit=${limit}, force=${force}`);

  const all = await prisma.product.findMany({
    where: { sellerId: seller.id },
    orderBy: { updatedAt: 'desc' },
    take: 300
  });

  const candidates = (
    force
      ? all
      : all.filter((p) => {
          const ar = String(p.nameAr || '').trim();
          const en = String(p.nameEn || '').trim();
          const ckb = String(p.nameCkb || '').trim();
          return !ar || en === ckb || !String(p.productModel || '').trim();
        })
  ).slice(0, limit);

  let updated = 0;
  for (const p of candidates) {
    process.stdout.write(`→ ${p.sku} … `);
    try {
      const localized = await localizeProductCopy(
        {
          name: p.nameEn || p.nameCkb,
          nameEn: p.nameEn,
          nameCkb: p.nameCkb,
          nameAr: p.nameAr,
          summary: p.summary,
          category: p.category,
          brand: p.brand,
          colors: p.colors,
          size: p.size,
          productType: p.productType
        },
        { force: true }
      );
      await prisma.product.update({
        where: { id: p.id },
        data: {
          nameEn: localized.nameEn,
          nameCkb: localized.nameCkb,
          nameAr: localized.nameAr,
          summary: localized.summary,
          productModel: localized.searchAliases || p.productModel
        }
      });
      updated += 1;
      console.log(`ok | ${localized.nameCkb} / ${localized.nameAr}`);
    } catch (e: any) {
      console.log(`FAIL ${e?.message || e}`);
    }
  }

  console.log(`Done. Updated ${updated}/${candidates.length}`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
