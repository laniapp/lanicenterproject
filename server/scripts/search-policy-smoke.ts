/**
 * Permanent search policy smoke tests.
 * Run: npx tsx scripts/search-policy-smoke.ts
 *
 * Invariants:
 * - Search never network-translates queries
 * - Known Latin slang → concept → only matching products
 * - Unknown Latin slang → empty (never random phones/shirts)
 */
import { resolveQueryConcepts, conceptTrilingual } from '../src/services/latinConceptAliases.js';
import { expandQueryTrilingual } from '../src/services/liteSearchAi.js';
import { aiRankProducts } from '../src/services/productI18n.js';
import type { CatalogSearchRow } from '../src/services/productI18n.js';

const catalog: CatalogSearchRow[] = [
  {
    id: 'tasbih-1',
    sku: 'T1',
    name: 'Brown Wooden Tasbih 99 Beads',
    nameCkb: 'تەزبیحی دار',
    nameAr: 'سبحة خشبية',
    brand: 'Nur',
    category: 'tasbih',
    type: 'Wood',
    colors: 'Brown',
    size: '99',
    summary: 'prayer beads',
    model: 'tasbih yadyxwa',
    searchDocument: 'tasbih تەزبیح سبحة yadyxwa prayer beads',
    embedding: null
  },
  {
    id: 'phone-1',
    sku: 'P1',
    name: 'Black Galaxy A55 Dual SIM',
    nameCkb: 'گالاکسی A55',
    nameAr: 'جالكسي',
    brand: 'Samsung',
    category: 'Smartphones',
    type: 'Phone',
    colors: 'Black',
    size: '128',
    summary: 'smartphone',
    model: '',
    searchDocument: 'galaxy phone smartphone mobile',
    embedding: null
  },
  {
    id: 'polo-1',
    sku: 'C1',
    name: 'Navy Cotton Men Polo Shirt',
    nameCkb: 'جلکێکی پیاوان',
    nameAr: 'قميص',
    brand: 'X',
    category: 'Clothing',
    type: 'Shirt',
    colors: 'Navy',
    size: 'M',
    summary: '',
    model: '',
    searchDocument: 'polo shirt clothing',
    embedding: null
  },
  {
    id: 'sofa-1',
    sku: 'S1',
    name: 'Green Velvet Sofa',
    nameCkb: 'سۆفای سەوز',
    nameAr: 'كنبة خضراء',
    brand: 'Home',
    category: 'sofa',
    type: 'Sofa',
    colors: 'Green',
    size: '',
    summary: 'sofa couch',
    model: '',
    searchDocument: 'sofa couch سۆفا كنبة sofay sewz',
    embedding: null
  },
  {
    id: 'cover-1',
    sku: 'CV1',
    name: 'Emerald Velvet Throw Pillow Cover',
    nameCkb: 'رووکەشی بالێفی مۆخمل',
    nameAr: 'غطاء وسادة',
    brand: 'DecorArt',
    category: 'Cushions & Throws',
    type: 'Cover',
    colors: 'Emerald',
    size: '',
    summary: 'pillow cover',
    model: '',
    searchDocument: 'رووکەش pillow cover rukeshy balefy moxml cushion',
    embedding: null
  }
];

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

async function main() {
  for (const q of ['yady xwa', 'yadyxwa', 'یادی خوا', 'tasbih', 'سبحة', 'تەزبیح']) {
    const c = resolveQueryConcepts(q);
    assert(c.includes('tasbih'), `expected tasbih for "${q}", got ${c}`);
  }
  assert(resolveQueryConcepts('kursi').includes('chair'), 'kursi → chair');
  assert(resolveQueryConcepts('sofa').includes('sofa'), 'sofa → sofa');
  assert(resolveQueryConcepts('lapekrdn').includes('wrap'), 'lapekrdn → wrap');
  assert(resolveQueryConcepts('لپەکردن').includes('wrap'), 'لپەکردن → wrap');
  assert(resolveQueryConcepts('rukeshy').includes('cushion'), 'rukeshy → cushion');

  const ex = await expandQueryTrilingual('yady xwa');
  assert(!!ex, 'expand missing');
  assert(
    !/islamic|wall art/i.test(`${ex!.en} ${ex!.ckb} ${ex!.ar}`),
    `GT junk in expand: ${JSON.stringify(ex)}`
  );
  assert(
    /tasbih|تەزبیح|سبحة|تسبیح/i.test(`${ex!.en} ${ex!.ckb} ${ex!.ar}`),
    `bad expand ${JSON.stringify(ex)}`
  );

  for (const q of ['yady xwa', 'yadyxwa', 'تەزبیح']) {
    const r = await aiRankProducts(q, catalog);
    assert(r.ids.includes('tasbih-1'), `${q} missing tasbih`);
    assert(!r.ids.includes('phone-1'), `${q} leaked phone`);
    assert(!r.ids.includes('polo-1'), `${q} leaked polo`);
  }

  const junk = await aiRankProducts('asdfghqxzy', catalog);
  assert(junk.ids.length === 0, `unknown Latin should be empty, got ${junk.ids}`);

  const wall = await aiRankProducts('Islamic wall art Yady Xwa', catalog);
  assert(!wall.ids.includes('phone-1'), 'wall-art phrase must not return phones');
  assert(!wall.ids.includes('polo-1'), 'wall-art phrase must not return polo');

  const sofa = await aiRankProducts('sofa', catalog);
  assert(sofa.ids.includes('sofa-1'), 'sofa missing');

  const cover = await aiRankProducts('rukeshy', catalog);
  assert(cover.ids.includes('cover-1'), 'rukeshy should find pillow cover');
  assert(!cover.ids.includes('phone-1'), 'rukeshy must not leak phone');

  console.log('search-policy-smoke: OK', {
    yady: conceptTrilingual('tasbih'),
    junkMode: junk.mode,
    wrap: resolveQueryConcepts('lapekrdn')
  });
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
