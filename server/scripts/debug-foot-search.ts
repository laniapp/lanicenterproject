import { prisma } from '../src/db.js';
import { expandLiteTokens } from '../src/services/liteSearchAi.js';
import {
  resolveQueryConcepts,
  conceptSearchForms
} from '../src/services/latinConceptAliases.js';
import { aiRankProducts } from '../src/services/productI18n.js';
import { getSearchIndex, MARKETPLACE_SEARCH_SCOPE } from '../src/services/searchIndex.js';

async function main() {
  const q = 'foot';
  console.log('concepts', resolveQueryConcepts(q));
  console.log('tokens', expandLiteTokens(q).slice(0, 40));
  console.log('forms sample', conceptSearchForms('footwear').slice(0, 25));

  const t0 = Date.now();
  const rows = await getSearchIndex(MARKETPLACE_SEARCH_SCOPE);
  console.log('index load ms', Date.now() - t0, 'n', rows.length);

  const t1 = Date.now();
  const ranked = await aiRankProducts(q, rows as any);
  console.log('rank ms', Date.now() - t1, 'mode', ranked.mode, 'n', ranked.ids.length);
  console.log('intent', ranked.intent);

  const top = ranked.ids.slice(0, 8);
  const products = await (prisma as any).product.findMany({
    where: { id: { in: top } },
    select: { id: true, nameEn: true, category: true, productType: true, searchDocument: true }
  });
  const byId = new Map(products.map((p: any) => [p.id, p]));
  for (const id of top) {
    const p: any = byId.get(id);
    const doc = String(p?.searchDocument || '').toLowerCase();
    const hitFoot = doc.includes('foot') || doc.includes('shoe') || doc.includes('پێڵاو');
    console.log(hitFoot ? 'OK' : 'BAD', p?.nameEn, '|', p?.category, p?.productType);
  }
  await prisma.$disconnect();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
