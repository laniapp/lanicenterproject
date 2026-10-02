/**
 * Descriptive NL search smoke (local ONNX embeddings).
 * Run: npx tsx scripts/search-description-smoke.ts
 *
 * Verifies English / Arabic / Kurdish descriptions map to the right catalog
 * items without cloud AI, and short unknown Latin slang stays empty.
 */
import { aiRankProducts } from '../src/services/productI18n.js';
import type { CatalogSearchRow } from '../src/services/productI18n.js';
import { ensureRowEmbeddings, preloadLocalEmbedder } from '../src/services/localEmbedder.js';
import { looksLikeDescriptiveQuery } from '../src/services/liteSearchAi.js';

const catalog: CatalogSearchRow[] = [
  {
    id: 'sofa-1',
    sku: 'SF1',
    name: 'Green Velvet Sofa',
    nameCkb: 'سۆفای مۆخملی سەوز',
    nameAr: 'كنبة مخمل خضراء',
    brand: 'HomeComfort',
    category: 'Living Room',
    type: 'Sofa',
    colors: 'Green',
    size: '3-seat',
    summary: 'comfortable soft couch for living room seating furniture',
    model: 'qanafa',
    searchDocument:
      'sofa couch soft seating living room comfortable velvet قەنەفە سۆفا كنبة جلوس غرفة المعيشة'
  },
  {
    id: 'vacuum-1',
    sku: 'VC1',
    name: 'Cordless Floor Vacuum Cleaner',
    nameCkb: 'مەکینەی پاککردنەوەی زەوی',
    nameAr: 'مكنسة كهربائية للأرضيات',
    brand: 'CleanPro',
    category: 'Appliances',
    type: 'Vacuum',
    colors: 'Black',
    size: '',
    summary: 'device to clean dirty floors dust carpet vacuum cleaner',
    model: '',
    searchDocument:
      'vacuum cleaner floor dirty dust mop appliance مكنسة جاروب پاککردنەوە زەوی'
  },
  {
    id: 'phone-1',
    sku: 'PH1',
    name: 'Galaxy A55 Smartphone',
    nameCkb: 'مۆبایلی گالاکسی',
    nameAr: 'هاتف جالكسي',
    brand: 'Samsung',
    category: 'Phones',
    type: 'Phone',
    colors: 'Black',
    size: '',
    summary: 'mobile phone smartphone',
    model: 'A55',
    searchDocument: 'phone smartphone mobile هاتف موبایل'
  },
  {
    id: 'chair-1',
    sku: 'CH1',
    name: 'Office Desk Chair',
    nameCkb: 'کورسی ئۆفیس',
    nameAr: 'كرسي مكتب',
    brand: 'Work',
    category: 'Office',
    type: 'Chair',
    colors: 'Gray',
    size: '',
    summary: 'rolling office chair',
    model: '',
    searchDocument: 'chair office desk seating کرسی كرسي'
  }
];

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

async function main() {
  console.log('preload local embedder…');
  const ok = await preloadLocalEmbedder();
  assert(ok, 'local embedder failed to load (set LOCAL_EMBEDDINGS=1)');

  console.log('embedding catalog passages…');
  const filled = await ensureRowEmbeddings(catalog, { maxCompute: catalog.length });
  console.log('embedded', filled, 'rows (disk cache may reuse)');

  const cases: Array<{ q: string; expectTop: string; allowModes?: string[] }> = [
    {
      q: 'a comfortable soft thing to sit on in the living room',
      expectTop: 'sofa-1',
      allowModes: ['semantic', 'hybrid', 'keyword', 'exact']
    },
    {
      q: 'device to clean dirty floor',
      expectTop: 'vacuum-1',
      allowModes: ['semantic', 'hybrid', 'keyword', 'exact']
    },
    {
      q: 'شيء مريح ناعم للجلوس في غرفة المعيشة',
      expectTop: 'sofa-1',
      allowModes: ['semantic', 'hybrid', 'keyword', 'exact']
    },
    {
      q: 'ئامێرێک بۆ پاککردنەوەی زەوی پیس',
      expectTop: 'vacuum-1',
      allowModes: ['semantic', 'hybrid', 'keyword', 'exact']
    }
  ];

  for (const c of cases) {
    assert(looksLikeDescriptiveQuery(c.q), `expected descriptive: ${c.q}`);
    const ranked = await aiRankProducts(c.q, catalog);
    console.log(JSON.stringify({ q: c.q, mode: ranked.mode, ids: ranked.ids.slice(0, 3) }));
    assert(ranked.ids.length > 0, `no hits for: ${c.q}`);
    assert(ranked.ids[0] === c.expectTop, `expected ${c.expectTop} first for "${c.q}", got ${ranked.ids[0]}`);
    if (c.allowModes) {
      assert(c.allowModes.includes(ranked.mode), `unexpected mode ${ranked.mode} for ${c.q}`);
    }
  }

  // Short unknown Latin slang must stay empty (policy).
  const slang = await aiRankProducts('asdfghqxzy', catalog);
  console.log(JSON.stringify({ q: 'asdfghqxzy', mode: slang.mode, ids: slang.ids }));
  assert(slang.ids.length === 0 && slang.mode === 'empty', 'unknown slang must stay empty');

  console.log('OK search-description-smoke');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
