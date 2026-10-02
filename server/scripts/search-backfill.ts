/**
 * Backfill searchDocument for all available products (no cloud embeddings).
 * Batched updates to avoid starving the API with thousands of single-row writes.
 * Usage: npx tsx scripts/search-backfill.ts [--force] [--limit=50] [--batch=100]
 */
import { prisma } from '../src/db.js';
import { buildSearchDocument } from '../src/services/searchIndex.js';

async function main() {
  const force = process.argv.includes('--force');
  const limArg = process.argv.find((a) => a.startsWith('--limit='));
  const batchArg = process.argv.find((a) => a.startsWith('--batch='));
  const limit = limArg ? Math.max(1, Number(limArg.split('=')[1]) || 0) : 0;
  const batchSize = Math.min(
    500,
    Math.max(10, Number(batchArg?.split('=')[1]) || 100),
  );

  const products = await (prisma as any).product.findMany({
    where: { isAvailable: true },
    orderBy: { updatedAt: 'desc' },
    ...(limit ? { take: limit } : {}),
  });

  console.log(
    `Backfill searchDocument for ${products.length} products (force=${force}, batch=${batchSize})`,
  );
  let ok = 0;
  let skipped = 0;
  let fail = 0;

  const pending: Array<{ id: string; searchDocument: string }> = [];
  for (const p of products) {
    const doc = buildSearchDocument(p);
    const hasDoc = String(p.searchDocument || '').trim().length > 0;
    if (!force && hasDoc) {
      skipped += 1;
      continue;
    }
    pending.push({ id: p.id, searchDocument: doc });
  }

  for (let i = 0; i < pending.length; i += batchSize) {
    const chunk = pending.slice(i, i + batchSize);
    try {
      await prisma.$transaction(
        chunk.map((row) =>
          (prisma as any).product.update({
            where: { id: row.id },
            data: { searchDocument: row.searchDocument },
          }),
        ),
      );
      ok += chunk.length;
      console.log(`… ${ok}/${pending.length} updated`);
    } catch (err) {
      // Fall back to per-row so one bad row does not abort the whole batch.
      for (const row of chunk) {
        try {
          await (prisma as any).product.update({
            where: { id: row.id },
            data: { searchDocument: row.searchDocument },
          });
          ok += 1;
        } catch (rowErr) {
          fail += 1;
          console.warn('fail', row.id, rowErr);
        }
      }
      console.log(`… ${ok}/${pending.length} updated (after batch fallback)`);
    }
    // Yield so the API event loop / pool can breathe between batches.
    await new Promise((r) => setTimeout(r, 25));
  }

  console.log({ ok, skipped, fail });
  await prisma.$disconnect();
}

main().catch(async (e) => {
  console.error(e);
  try {
    await prisma.$disconnect();
  } catch {
    /* ignore */
  }
  process.exit(1);
});
