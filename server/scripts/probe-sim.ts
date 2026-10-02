import { getSearchIndex, semanticTopK } from '../src/services/searchIndex.js';
import { prisma } from '../src/db.js';

async function main() {
  const seller = await (prisma as any).product.findFirst({
    where: { isAvailable: true },
    select: { sellerId: true }
  });
  const rows = await getSearchIndex(seller.sellerId);
  console.log('rows with emb', rows.filter((r) => r.embedding).length);
  for (const q of ['sofa', 'xyznotaproduct999', 'green velvet couch', 'كنبة']) {
    const top = await semanticTopK(q, rows, 5, 0.0);
    console.log(q, top.map((t) => t.score.toFixed(3)).join(', '));
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error(e);
  process.exit(1);
});
