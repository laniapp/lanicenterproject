import { getSearchIndex, MARKETPLACE_SEARCH_SCOPE } from '../src/services/searchIndex.js';
import { expandLiteTokens, foldText, liteMultilingualRank } from '../src/services/liteSearchAi.js';
import { conceptSearchForms, latinCompact, latinSkeleton } from '../src/services/latinConceptAliases.js';
import { bm25Rank, buildSearchSuggestions, aiRankProducts } from '../src/services/productI18n.js';
import { buildFlatMarketplaceLexicon } from '../src/services/conceptLexicon/index.js';
import { prisma } from '../src/db.js';

async function main() {
  process.env.LOCAL_EMBEDDINGS = '0';
  let t = Date.now();
  const flat = buildFlatMarketplaceLexicon();
  console.log('buildFlat once', Date.now() - t, 'keys', Object.keys(flat).length);

  t = Date.now();
  for (let i = 0; i < 100; i++) buildFlatMarketplaceLexicon();
  console.log('buildFlat x100', Date.now() - t);

  const rows = await getSearchIndex(MARKETPLACE_SEARCH_SCOPE);
  console.log('n', rows.length);

  t = Date.now();
  const tokens = expandLiteTokens('foot');
  console.log('expand', Date.now() - t, 'tok', tokens.length, 'sofa?', tokens.includes('sofa'));

  t = Date.now();
  for (const p of rows) {
    const blob = [p.name, p.nameCkb, p.nameAr, p.searchDocument].join(' ');
    foldText(blob);
    latinCompact(blob);
    latinSkeleton(blob);
  }
  console.log('fold+latin all docs', Date.now() - t);

  t = Date.now();
  buildSearchSuggestions('foot', rows as any);
  console.log('suggestions', Date.now() - t);

  t = Date.now();
  const ranked = await liteMultilingualRank('foot', rows as any, {
    bm25Rank,
    buildSuggestions: buildSearchSuggestions,
    looksLikeChat: () => false
  });
  console.log('full rank', Date.now() - t, ranked.mode, ranked.intent);

  t = Date.now();
  await aiRankProducts('foot', rows as any);
  console.log('aiRankProducts', Date.now() - t);

  await prisma.$disconnect();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
