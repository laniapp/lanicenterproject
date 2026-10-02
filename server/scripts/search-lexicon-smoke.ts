/**
 * Cross-lingual concept lexicon smoke.
 * Run: npx tsx scripts/search-lexicon-smoke.ts
 *
 * Verifies foot / پێڵاو / حذاء / qadam resolve to the same concept and
 * the same ranked product set (strict concept policy).
 */
import {
  resolveQueryConcepts,
  conceptSearchForms,
  conceptTrilingual,
  resetLatinConceptIndex
} from '../src/services/latinConceptAliases.js';
import { aiRankProducts } from '../src/services/productI18n.js';
import type { CatalogSearchRow } from '../src/services/productI18n.js';
import { resetConceptLexicon } from '../src/services/conceptLexicon/index.js';

const catalog: CatalogSearchRow[] = [
  {
    id: 'shoe-1',
    sku: 'SH1',
    name: 'Pink Kids Light-Up Sneakers',
    nameCkb: 'پێڵاوی منداڵانی ڕووناک',
    nameAr: 'حذاء أطفال',
    brand: 'KidStep',
    category: 'Kids Shoes',
    type: 'Shoes',
    colors: 'Pink',
    size: '28',
    summary: 'sneakers footwear boots',
    model: 'pelaw',
    searchDocument: 'shoes sneakers پێڵاو حذاء footwear pelaw qadam foot',
    embedding: null
  },
  {
    id: 'phone-1',
    sku: 'P1',
    name: 'Black Galaxy A55',
    nameCkb: 'گالاکسی',
    nameAr: 'جالكسي',
    brand: 'Samsung',
    category: 'Smartphones',
    type: 'Phone',
    colors: 'Black',
    size: '',
    summary: 'phone',
    model: '',
    searchDocument: 'phone smartphone mobile',
    embedding: null
  },
  {
    id: 'sofa-1',
    sku: 'S1',
    name: 'Green Velvet Sofa',
    nameCkb: 'سۆفا',
    nameAr: 'كنبة',
    brand: 'Home',
    category: 'sofa',
    type: 'Sofa',
    colors: 'Green',
    size: '',
    summary: '',
    model: '',
    searchDocument: 'sofa couch',
    embedding: null
  }
];

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

function sameSet(a: string[], b: string[]) {
  const sa = [...a].sort().join(',');
  const sb = [...b].sort().join(',');
  return sa === sb;
}

async function main() {
  resetLatinConceptIndex();
  resetConceptLexicon();

  const queries = ['foot', 'قەدەم', 'qadam', 'پێڵاو', 'حذاء', 'shoes', 'footwear', 'sneakers'];
  const concepts = queries.map((q) => resolveQueryConcepts(q));

  for (let i = 0; i < queries.length; i++) {
    assert(
      concepts[i].includes('footwear'),
      `"${queries[i]}" → expected footwear, got ${concepts[i]}`
    );
  }

  const forms = conceptSearchForms('footwear');
  assert(forms.some((f) => /shoe|پێڵاو|حذاء|foot/i.test(f)), `footwear forms weak: ${forms.slice(0, 12)}`);

  const rankedSets: string[][] = [];
  for (const q of ['foot', 'پێڵاو', 'حذاء', 'qadam']) {
    const r = await aiRankProducts(q, catalog);
    assert(r.ids.includes('shoe-1'), `${q} missing shoe-1 (ids=${r.ids})`);
    assert(!r.ids.includes('phone-1'), `${q} leaked phone`);
    assert(!r.ids.includes('sofa-1'), `${q} leaked sofa`);
    rankedSets.push(r.ids);
  }
  assert(
    rankedSets.every((ids) => sameSet(ids, rankedSets[0])),
    `product sets diverge: ${JSON.stringify(rankedSets)}`
  );

  // wrap still distinct
  assert(resolveQueryConcepts('lapekrdn').includes('wrap'), 'lapekrdn → wrap');
  assert(!resolveQueryConcepts('lapekrdn').includes('footwear'), 'wrap must not be footwear');

  console.log('search-lexicon-smoke: OK', {
    footwear: conceptTrilingual('footwear'),
    sampleForms: conceptSearchForms('footwear').slice(0, 14),
    sharedIds: rankedSets[0]
  });
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
