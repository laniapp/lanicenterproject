import {
  freeGoogleTranslate,
  translateTrilingual,
  guessSourceLang
} from './freeGoogleTranslate.js';
import { allowFreeGoogleTranslate, allowGeminiTranslate } from './aiMode.js';
import { geminiGenerateJson } from './geminiClient.js';
import { lexiconAliasesFromText } from './marketplaceLexicon.js';
import { resolveQueryConcepts, conceptSearchForms, looksLikeLatinRomanization } from './latinConceptAliases.js';

export type LocalizedProductCopy = {
  nameEn: string;
  nameCkb: string;
  nameAr: string;
  /** Packed JSON with en/ckb/ar — store in Product.summary */
  summary: string;
  summaryEn: string;
  summaryCkb: string;
  summaryAr: string;
  /** Space/comma aliases to improve search (stored in productModel). */
  searchAliases: string;
};

export type SummaryLocales = { en: string; ckb: string; ar: string };

const SUMMARY_MARKER = '"ckb"';

/** Pack three summary locales into one DB string (JSON). */
export function packSummaryLocales(locales: SummaryLocales): string {
  const en = String(locales.en || '').trim();
  const ckb = String(locales.ckb || '').trim();
  const ar = String(locales.ar || '').trim();
  if (!en && !ckb && !ar) return '';
  // Prefer JSON so Flutter/API can pick by app language without calling AI.
  return JSON.stringify({ en, ckb, ar });
}

/** Unpack summary from DB (JSON or legacy plain text). */
export function unpackSummaryLocales(raw: string | null | undefined): SummaryLocales {
  const text = String(raw || '').trim();
  if (!text) return { en: '', ckb: '', ar: '' };
  if (text.startsWith('{') && text.includes(SUMMARY_MARKER)) {
    try {
      const parsed = JSON.parse(text) as Partial<SummaryLocales>;
      return {
        en: String(parsed.en || '').trim(),
        ckb: String(parsed.ckb || '').trim(),
        ar: String(parsed.ar || '').trim()
      };
    } catch {
      /* fall through */
    }
  }
  return { en: text, ckb: text, ar: text };
}

export function pickSummaryLocale(
  raw: string | null | undefined,
  lang: 'en' | 'ckb' | 'ar'
): string {
  const locales = unpackSummaryLocales(raw);
  const primary = locales[lang] || '';
  if (primary) return primary;
  return locales.ckb || locales.en || locales.ar || '';
}

export type ProductLocaleInput = {
  name?: string | null;
  nameEn?: string | null;
  nameCkb?: string | null;
  nameAr?: string | null;
  summary?: string | null;
  description?: string | null;
  category?: string | null;
  brand?: string | null;
  colors?: string | null;
  size?: string | null;
  productType?: string | null;
};

/** Prefer source text in read order: latin Kurdish → Kurdish → Arabic → English. */
function pickSourceName(input: ProductLocaleInput): string {
  const ckb = String(input.nameCkb || '').trim();
  const ar = String(input.nameAr || '').trim();
  const en = String(input.nameEn || '').trim();
  const name = String(input.name || '').trim();
  const pool = [name, ckb, ar, en].filter(Boolean);
  const latinHit = pool.find((s) => looksLikeLatinRomanization(s));
  if (latinHit) return latinHit;
  if (ckb) return ckb;
  if (ar) return ar;
  if (en) return en;
  return name;
}

function fallbackLocalize(input: ProductLocaleInput): LocalizedProductCopy {
  const name = pickSourceName(input) || 'Product';
  const plain = String(input.summary || input.description || '').trim() || name;
  const unpacked = unpackSummaryLocales(plain);
  const summaryEn = unpacked.en || plain;
  const summaryCkb = unpacked.ckb || plain;
  const summaryAr = unpacked.ar || plain;
  return {
    nameEn: String(input.nameEn || name).trim() || name,
    nameCkb: String(input.nameCkb || name).trim() || name,
    nameAr: String(input.nameAr || name).trim() || name,
    summaryEn,
    summaryCkb,
    summaryAr,
    summary: packSummaryLocales({ en: summaryEn, ckb: summaryCkb, ar: summaryAr }),
    searchAliases: ''
  };
}

/** Fill missing en/ckb/ar names (+ summary + search aliases). Local Gemini only. */
export async function localizeProductCopy(
  input: ProductLocaleInput,
  opts?: { force?: boolean }
): Promise<LocalizedProductCopy> {
  const base = fallbackLocalize(input);
  const force = Boolean(opts?.force);
  const hasAllNames =
    Boolean(input.nameEn?.trim()) &&
    Boolean(input.nameCkb?.trim()) &&
    Boolean(input.nameAr?.trim()) &&
    String(input.nameEn).trim() !== String(input.nameCkb).trim();

  if (!force && hasAllNames && String(input.nameAr || '').trim()) {
    const unpacked = unpackSummaryLocales(
      String(input.summary || input.description || base.summary)
    );
    return {
      nameEn: String(input.nameEn).trim(),
      nameCkb: String(input.nameCkb).trim(),
      nameAr: String(input.nameAr).trim(),
      summaryEn: unpacked.en || base.summaryEn,
      summaryCkb: unpacked.ckb || base.summaryCkb,
      summaryAr: unpacked.ar || base.summaryAr,
      summary: packSummaryLocales({
        en: unpacked.en || base.summaryEn,
        ckb: unpacked.ckb || base.summaryCkb,
        ar: unpacked.ar || base.summaryAr
      }),
      searchAliases: ''
    };
  }

  if (allowGeminiTranslate()) {
    try {
      const fromGemini = await localizeViaGemini(input, base);
      if (fromGemini) return fromGemini;
    } catch (err) {
      console.warn('[i18n] Gemini localize failed', (err as Error)?.message || err);
    }
  }

  // Emergency only — FREE_GOOGLE_TRANSLATE=1
  if (allowFreeGoogleTranslate()) {
    try {
      const fromFree = await localizeViaFreeGoogle(input, base);
      if (fromFree) return fromFree;
    } catch (err) {
      console.warn('[i18n] free Google Translate failed', err);
    }
  }

  return base;
}

async function localizeViaGemini(
  input: ProductLocaleInput,
  base: LocalizedProductCopy
): Promise<LocalizedProductCopy | null> {
  const sourceName = pickSourceName(input) || base.nameEn;
  const plainSummary =
    String(input.summary || input.description || '').trim() || sourceName;
  const unpacked = unpackSummaryLocales(plainSummary);
  const summarySource =
    unpacked.ckb || unpacked.ar || unpacked.en || plainSummary;

  const loc = await geminiGenerateJson<any>({
    temperature: 0.2,
    timeoutMs: 20000,
    maxTokens: 550,
    taskType: 'kurdish',
    dialect: 'ckb',
    system:
      'Localize product for Iraq marketplace. Understand Sorani, Kurmanji (Hawar), Badînî, Hawrami, Southern Kurdish, Arabic, English. Output native Sorani Arabic-script in nameCkb (Kurdish Academy letters only); Latin Kurmanji aliases in latin/searchAliases. Never use Arabic ك ي ة أ إ ؤ.',
    prompt: `Localize product. Read order: latin-Kurdish→Kurdish→Arabic→English.
Title: ${String(sourceName).slice(0, 120)}
Desc: ${String(summarySource).slice(0, 180)}
{"latin":"","nameCkb":"","nameAr":"","nameEn":"","summaryCkb":"","summaryAr":"","summaryEn":"","searchAliases":""}`
  });

  const { normalizeKurdishText } = await import('./kurdishNormalize.js');

  const nameEn =
    String(input.nameEn || '').trim() ||
    String(loc?.nameEn || '').trim() ||
    base.nameEn;
  const nameCkb = normalizeKurdishText(
    String(input.nameCkb || '').trim() ||
      String(loc?.nameCkb || '').trim() ||
      base.nameCkb
  );
  const nameAr =
    String(input.nameAr || '').trim() ||
    String(loc?.nameAr || '').trim() ||
    base.nameAr;
  const summaryEn = unpacked.en || String(loc?.summaryEn || '').trim() || base.summaryEn;
  const summaryCkb = normalizeKurdishText(
    unpacked.ckb || String(loc?.summaryCkb || '').trim() || base.summaryCkb
  );
  const summaryAr =
    unpacked.ar || String(loc?.summaryAr || '').trim() || base.summaryAr;

  const aliasSeed = [
    String(loc?.latin || ''),
    sourceName,
    nameCkb,
    nameAr,
    nameEn,
    input.category,
    input.brand,
    String(loc?.searchAliases || '')
  ]
    .filter(Boolean)
    .join(' ');
  const aliases = [
    ...lexiconAliasesFromText(aliasSeed, 20),
    ...String(loc?.searchAliases || '')
      .split(/[,،]/)
      .map((s) => s.trim())
      .filter(Boolean)
  ];

  return {
    nameEn,
    nameCkb,
    nameAr,
    summaryEn,
    summaryCkb,
    summaryAr,
    summary: packSummaryLocales({
      en: summaryEn,
      ckb: summaryCkb,
      ar: summaryAr
    }),
    searchAliases: [...new Set(aliases.map((a) => a.trim()).filter(Boolean))]
      .slice(0, 24)
      .join(', ')
  };
}

async function localizeViaFreeGoogle(
  input: ProductLocaleInput,
  base: LocalizedProductCopy
): Promise<LocalizedProductCopy | null> {
  const sourceName = pickSourceName(input) || base.nameEn;
  const from = guessSourceLang(sourceName);
  const nameTri = await translateTrilingual(sourceName, from);

  const plainSummary = String(input.summary || input.description || '').trim() || sourceName;
  const unpacked = unpackSummaryLocales(plainSummary);
  const summarySource =
    unpacked.ckb || unpacked.ar || unpacked.en || plainSummary;
  const sumFrom = guessSourceLang(summarySource);
  const sumTri = await translateTrilingual(summarySource, sumFrom);

  const nameEn = String(input.nameEn || '').trim() || nameTri.en || base.nameEn;
  const nameCkb = String(input.nameCkb || '').trim() || nameTri.ckb || base.nameCkb;
  const nameAr = String(input.nameAr || '').trim() || nameTri.ar || base.nameAr;

  const summaryEn = unpacked.en || sumTri.en || base.summaryEn;
  const summaryCkb = unpacked.ckb || sumTri.ckb || base.summaryCkb;
  const summaryAr = unpacked.ar || sumTri.ar || base.summaryAr;

  const aliasSeed = [
    sourceName,
    nameEn,
    nameCkb,
    nameAr,
    input.category,
    input.brand,
    input.colors,
    input.productType
  ]
    .filter(Boolean)
    .join(' ');
  const aliases = lexiconAliasesFromText(aliasSeed, 20);

  const enBits = nameEn
    .split(/\s+/)
    .map((t) => t.trim())
    .filter((t) => t.length >= 3)
    .slice(0, 4);
  for (const bit of enBits) {
    const ckbBit = await freeGoogleTranslate(bit, 'ckb', 'en');
    const arBit = await freeGoogleTranslate(bit, 'ar', 'en');
    if (ckbBit) aliases.push(ckbBit);
    if (arBit) aliases.push(arBit);
  }

  return {
    nameEn,
    nameCkb,
    nameAr,
    summaryEn,
    summaryCkb,
    summaryAr,
    summary: packSummaryLocales({
      en: summaryEn,
      ckb: summaryCkb,
      ar: summaryAr
    }),
    searchAliases: [...new Set(aliases.map((a) => a.trim()).filter(Boolean))].slice(0, 24).join(', ')
  };
}

/** Translate a short label (category/collection) into en/ckb/ar. */
export async function localizeLabelCopy(source: string): Promise<{
  nameEn: string;
  nameCkb: string;
  nameAr: string;
}> {
  const name = String(source || '').trim() || 'General';
  const fallback = { nameEn: name, nameCkb: name, nameAr: name };

  if (allowGeminiTranslate()) {
    try {
      const loc = await geminiGenerateJson<any>({
        temperature: 0,
        timeoutMs: 12000,
        maxTokens: 120,
        prompt: `Translate label "${String(name).slice(0, 60)}" order latin→ckb→ar→en → {"latin":"","nameCkb":"","nameAr":"","nameEn":""}`
      });
      const nameEn = String(loc?.nameEn || '').trim();
      const nameCkb = String(loc?.nameCkb || '').trim();
      const nameAr = String(loc?.nameAr || '').trim();
      const latin = String(loc?.latin || '').trim();
      if (nameEn || nameCkb || nameAr || latin) {
        return {
          nameEn: nameEn || latin || name,
          nameCkb: nameCkb || name,
          nameAr: nameAr || name
        };
      }
    } catch (err) {
      console.warn('[i18n] Gemini label failed', (err as Error)?.message || err);
    }
  }

  if (allowFreeGoogleTranslate()) {
    try {
      const tri = await translateTrilingual(name, guessSourceLang(name));
      if (tri.en || tri.ckb || tri.ar) {
        return {
          nameEn: tri.en || name,
          nameCkb: tri.ckb || name,
          nameAr: tri.ar || name
        };
      }
    } catch {
      /* fall through */
    }
  }

  return fallback;
}

/**
 * Apply free-translate localization in the background after a product is saved.
 * Customers never wait — translations are written into the DB once.
 */
export function scheduleProductLocalization(
  productId: string,
  input: ProductLocaleInput,
  update: (data: {
    nameEn: string;
    nameCkb: string;
    nameAr: string;
    summary: string;
    productModel: string | null;
  }) => Promise<unknown>
): void {
  setImmediate(() => {
    void (async () => {
      try {
        // Skip paid re-translate when all three names already differ (cheap path).
        const localized = await localizeProductCopy(input, { force: false });
        await update({
          nameEn: localized.nameEn,
          nameCkb: localized.nameCkb,
          nameAr: localized.nameAr,
          summary: localized.summary,
          productModel: localized.searchAliases || null
        });
        try {
          const { refreshProductSearchFields } = await import('./searchIndex.js');
          await refreshProductSearchFields(productId);
        } catch (err) {
          console.warn('[i18n] search index refresh failed', productId, err);
        }
      } catch (err) {
        console.error('[i18n] background product localize failed', productId, err);
      }
    })();
  });
}

export type CatalogSearchRow = {
  id: string;
  sku: string;
  name: string;
  nameCkb: string;
  nameAr: string;
  brand: string;
  category: string;
  type: string;
  colors: string;
  size: string;
  summary: string;
  model: string;
  searchDocument?: string;
  /** Optional precomputed embedding from search index. */
  embedding?: number[] | null;
};

/** Kurdish/Arabic/English retail synonyms for furniture search without AI. */
const LOCAL_SYNONYMS: Record<string, string[]> = {
  sofa: ['sofa', 'couch', 'سۆفا', 'سۆفە', 'كنبة', 'كنب', 'قعدە'],
  chair: ['chair', 'کرسی', 'کورسی', 'كرسي', 'صندلی'],
  table: ['table', 'مێز', 'طاولة', 'میز'],
  bed: ['bed', 'جێگا', 'جێگای خەوتن', 'سرير', 'تەخت'],
  lamp: ['lamp', 'چراغ', 'چرای', 'مصباح', 'لايت', 'light'],
  rug: ['rug', 'carpet', 'فەرش', 'سجادة', 'موکێت'],
  mirror: ['mirror', 'ئاوێنە', 'مرآة'],
  desk: ['desk', 'مێزی کار', 'مكتب', 'office'],
  shelf: ['shelf', 'bookshelf', 'ڕەف', 'رف', 'کتێبخانە'],
  cabinet: ['cabinet', 'sideboard', 'کابینێت', 'خزانة', 'دولاب'],
  wood: ['wood', 'wooden', 'oak', 'walnut', 'دار', 'خشبي', 'خشب'],
  velvet: ['velvet', 'مۆخمل', 'مخمل'],
  green: ['green', 'سەوز', 'أخضر'],
  gold: ['gold', 'زێڕ', 'ذهبي', 'brass', 'نحاسي'],
  white: ['white', 'سپی', 'أبيض'],
  black: ['black', 'ڕەش', 'أسود'],
  storage: ['storage', 'کۆگا', 'تخزين'],
  bedroom: ['bedroom', 'ژووری خەوتن', 'غرفة نوم'],
  living: ['living', 'ژووری دانیشتن', 'صالة', 'salon'],
  dining: ['dining', 'خواردن', 'طعام'],
  modern: ['modern', 'مۆدێرن', 'حديث'],
  cheap: ['cheap', 'ھەرزان', 'رخيص', 'ارزان'],
  luxury: ['luxury', 'لوکس', 'فاخر', 'vip'],
  // Marketplace / Islamic goods (common buyer queries in IQ)
  tasbih: [
    'tasbih',
    'تەزبیح',
    'تەزبیحی',
    'تەسبیح',
    'تسبیح',
    'تسبحة',
    'سبحة',
    'سبحه',
    'beads',
    'prayer beads',
    'misbaha',
    'مسبحة',
    'یادی خوا',
    'یادیخوا',
    'یادی خودا',
    'یادیخودا',
    'yadyxwa',
    'yadi xwa',
    'yadixwa',
    'zikr',
    'dhikr'
  ],
  phone: [
    'phone',
    'smartphone',
    'موبایل',
    'مۆبایل',
    'تەلەفۆن',
    'هاتف',
    'جوال',
    'iphone',
    // Do NOT add brand tokens (samsung/galaxy/pixel/…) — they pollute Prisma `contains`
    // recall and collapse q=phone into one ASIN clone stack.
  ],
  shoes: ['shoes', 'sneakers', 'پێڵاو', 'حذاء', 'كفش', 'كوتشي'],
  bag: ['bag', 'جانتا', 'جانتای', 'حقيبة', 'كيف'],
  watch: ['watch', 'کاتژمێر', 'ساعة'],
  perfume: ['perfume', 'cologne', 'عطر', 'عەتر', 'بۆن', 'كولونيا'],
  dress: ['dress', 'جلوبەرگ', 'فستان', 'كسوة'],
  tv: ['tv', 'television', 'تەلەفزیۆن', 'تەلەفیزیۆن', 'تلفزيون', 'smart tv', 'oled', 'qled'],
  laptop: ['laptop', 'notebook', 'macbook', 'لابتۆپ', 'لابتوب', 'حاسوب'],
  tablet: ['tablet', 'ipad', 'تابلێت', 'تابلت', 'لوحي'],
  desktop: [
    'desktop',
    'pc',
    'workstation',
    'tower',
    'کۆمپیوتەر',
    'كمبيوتر',
    'مكتبي',
    'وەرکستەیشن',
  ],
  charger: ['charger', 'شارژەر', 'شاحن'],
  earbuds: ['earbuds', 'headphones', 'گوێچکە', 'سماعات', 'airpods']
};

export type SearchIntent = {
  colors: string[];
  categories: string[];
  brands: string[];
  wantsDeal: boolean;
  wantsVip: boolean;
};

/** Expand / normalize a shopper query into a smarter search string + intent. */
export function rewriteSearchQuery(q: string): {
  rewritten: string;
  tokens: string[];
  intent: SearchIntent;
} {
  const tokens = expandSearchTokens(q);
  const intent: SearchIntent = {
    colors: [],
    categories: [],
    brands: [],
    wantsDeal: false,
    wantsVip: false
  };
  const n = norm(q);
  const colorKeys = ['green', 'gold', 'white', 'black'];
  const catKeys = [
    'sofa',
    'chair',
    'table',
    'bed',
    'lamp',
    'rug',
    'mirror',
    'desk',
    'shelf',
    'cabinet',
    'bedroom',
    'living',
    'dining',
    'tasbih',
    'phone',
    'shoes',
    'bag',
    'watch',
    'perfume',
    'dress'
  ];
  for (const c of colorKeys) {
    if (tokens.includes(c) || n.includes(c)) intent.colors.push(c);
  }
  for (const c of catKeys) {
    if (tokens.includes(c)) intent.categories.push(c);
  }
  if (tokens.includes('cheap') || /\b(deal|sale|discount|داشکان|عرض)\b/i.test(q)) {
    intent.wantsDeal = true;
  }
  if (tokens.includes('luxury') || /\bvip\b/i.test(q)) {
    intent.wantsVip = true;
  }
  const rewritten = tokens.length ? tokens.slice(0, 12).join(' ') : String(q || '').trim();
  return { rewritten, tokens, intent };
}

function levenshtein(a: string, b: string): number {
  if (a === b) return 0;
  if (!a.length) return b.length;
  if (!b.length) return a.length;
  const row = new Array(b.length + 1);
  for (let j = 0; j <= b.length; j++) row[j] = j;
  for (let i = 1; i <= a.length; i++) {
    let prev = i - 1;
    row[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const cur = row[j];
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      row[j] = Math.min(row[j] + 1, row[j - 1] + 1, prev + cost);
      prev = cur;
    }
  }
  return row[b.length];
}

/** Typo-tolerant boosts for short catalog tokens (edit distance ≤ 1–2). */
function fuzzyCatalogBoost(
  q: string,
  catalog: CatalogSearchRow[]
): Array<{ id: string; score: number }> {
  const qTokens = tokenizeBm25(q).filter((t) => t.length >= 3);
  if (!qTokens.length) return [];
  const out: Array<{ id: string; score: number }> = [];
  for (const p of catalog) {
    const nameTokens = new Set(
      tokenizeBm25(`${p.name} ${p.nameCkb} ${p.nameAr} ${p.brand} ${p.sku}`)
    );
    let score = 0;
    for (const qt of qTokens) {
      const maxDist = qt.length <= 4 ? 1 : 2;
      for (const nt of nameTokens) {
        if (Math.abs(nt.length - qt.length) > maxDist) continue;
        const d = levenshtein(qt, nt);
        if (d === 0) score += 40;
        else if (d === 1) score += 22;
        else if (d === 2 && qt.length >= 5) score += 10;
      }
    }
    if (score >= 18) out.push({ id: p.id, score });
  }
  return out.sort((a, b) => b.score - a.score);
}

/** Prefix suggestions from brands / names when the query is short or empty-ish. */
export function buildSearchSuggestions(
  q: string,
  catalog: CatalogSearchRow[],
  limit = 8
): string[] {
  const needle = norm(q);
  const seen = new Set<string>();
  const out: string[] = [];
  const push = (s: string) => {
    const t = String(s || '').trim();
    if (t.length < 2) return;
    const key = norm(t);
    if (!key || seen.has(key)) return;
    seen.add(key);
    out.push(t);
  };
  for (const p of catalog) {
    if (out.length >= limit) break;
    for (const cand of [p.brand, p.nameCkb, p.nameAr, p.name, p.category]) {
      if (!cand) continue;
      const n = norm(cand);
      if (!needle || n.startsWith(needle) || n.includes(needle)) {
        push(cand);
        if (out.length >= limit) break;
      }
    }
  }
  // Synonym seed suggestions for empty / very short queries
  if (out.length < limit && needle.length < 2) {
    for (const key of ['sofa', 'tasbih', 'chair', 'table', 'phone', 'perfume']) {
      const syns = LOCAL_SYNONYMS[key];
      if (syns?.[0]) push(syns[0]);
      if (out.length >= limit) break;
    }
  }
  return out.slice(0, limit);
}

export function expandSearchTokens(q: string): string[] {
  const raw = String(q || '')
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s\-_/]/gu, ' ')
    .split(/\s+/)
    .map((t) => t.trim())
    .filter((t) => t.length >= 1);

  const out = new Set<string>();
  for (const token of raw) {
    if (token.length >= 2) out.add(token);
    for (const [key, syns] of Object.entries(LOCAL_SYNONYMS)) {
      // Exact token ↔ synonym only (no substring includes — caused false explosions).
      if (token === key || syns.some((s) => s.toLowerCase() === token)) {
        out.add(key);
        for (const s of syns) out.add(s.toLowerCase());
      }
    }
  }

  // Same Latin/concept resolver as lite search (keeps ?q= fallback consistent).
  for (const concept of resolveQueryConcepts(q)) {
    out.add(concept);
    for (const f of conceptSearchForms(concept)) {
      if (f.length >= 2) out.add(f.toLowerCase());
    }
  }

  return [...out].slice(0, 40);
}

function haystack(p: CatalogSearchRow): string {
  return [
    p.name,
    p.nameCkb,
    p.nameAr,
    p.brand,
    p.category,
    p.type,
    p.colors,
    p.size,
    p.summary,
    p.model,
    p.sku
  ]
    .join(' ')
    .toLowerCase();
}

function norm(s: string): string {
  return String(s || '')
    .toLowerCase()
    .normalize('NFKC')
    // Arabic alef variants → ا ; yeh/alef maksura → ي ; teh marbuta → ه
    .replace(/[\u0622\u0623\u0625\u0671]/g, '\u0627')
    .replace(/[\u0649\u06CC]/g, '\u064A')
    .replace(/\u0629/g, '\u0647')
    // Kurdish / Arabic heh variants
    .replace(/[\u06D5\u06BE\u06C1]/g, '\u0647')
    .replace(/[^\p{L}\p{N}\s\-_/]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

/** Avoid mid-token hits (`phone` ⊂ `headphones`) while allowing compounds (`smartphone`, `iphone`). */
function wordBoundIncludes(hay: string, needle: string): boolean {
  const h = String(hay || '');
  const n = String(needle || '');
  if (!h || !n) return false;
  if (h === n) return true;
  const tokens = h.split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  // Arabic / Kurdish needles: exact token only. Latin-style suffix compounds
  // create false positives (جوال ⊂ كاجوال "casual").
  if (/[\u0600-\u06FF\u0750-\u077F]/.test(n)) {
    return tokens.some((tok) => tok === n);
  }
  // Accessory prefixes that end with the needle as a coincidence (headphones ≠ phone).
  const denyPrefix = new Set(['head', 'ear', 'micro', 'speaker', 'pay']);
  for (const tok of tokens) {
    if (tok === n) return true;
    if (tok.startsWith(n) && tok.length === n.length) return true;
    if (tok.startsWith(n) && tok.length > n.length) {
      // Prefix match only for exact token equality handled above; allow startswith
      // when the remainder is a short model/glue suffix (phone16) not a long word.
      const rest = tok.slice(n.length);
      if (rest.length <= 4 && /^[\p{N}\-_]*$/u.test(rest)) return true;
    }
    // Suffix compounds (smartphone / iphone / telephone) — not mid-token (headphones).
    if (n.length >= 4 && tok.length > n.length && tok.endsWith(n)) {
      const prefix = tok.slice(0, tok.length - n.length);
      if (!denyPrefix.has(prefix) && prefix.length <= 6) return true;
    }
  }
  return false;
}

/** Exact-match-first catalog scorer. Low scores are discarded by the AI ranker. */
export function scoreCatalogMatch(q: string, catalog: CatalogSearchRow[]): Array<{ id: string; score: number }> {
  const tokens = expandSearchTokens(q);
  const needle = norm(q);
  if (!needle && !tokens.length) return [];

  const scored = catalog
    .map((p) => {
      const nameEn = norm(p.name);
      const nameCkb = norm(p.nameCkb);
      const nameAr = norm(p.nameAr);
      const sku = norm(p.sku);
      const brand = norm(p.brand);
      const cat = norm(p.category);
      const h = haystack(p);
      let score = 0;

      // Exact / near-exact identity matches (highest priority)
      if (needle && (nameEn === needle || nameCkb === needle || nameAr === needle || sku === needle)) {
        score += 200;
      } else if (
        needle &&
        (nameEn.startsWith(needle) || nameCkb.startsWith(needle) || nameAr.startsWith(needle))
      ) {
        score += 140;
      } else if (
        needle &&
        (wordBoundIncludes(nameEn, needle) ||
          wordBoundIncludes(nameCkb, needle) ||
          wordBoundIncludes(nameAr, needle))
      ) {
        score += 100;
      } else if (needle && wordBoundIncludes(h, needle)) {
        score += 55;
      }

      // SKU / brand / category exact token hits
      for (const t of tokens) {
        if (t.length < 2) continue;
        if (sku === t) score += 120;
        if (nameEn === t || nameCkb === t || nameAr === t) score += 90;
        if (brand === t || cat === t) score += 35;
        if (
          wordBoundIncludes(nameEn, t) ||
          wordBoundIncludes(nameCkb, t) ||
          wordBoundIncludes(nameAr, t)
        ) {
          score += t.length >= 4 ? 18 : 10;
        } else if (wordBoundIncludes(h, t)) {
          score += t.length >= 4 ? 6 : 3;
        }
      }

      // All query tokens present in a name → strong phrase coverage
      const nameBlob = `${nameEn} ${nameCkb} ${nameAr}`;
      const meaningful = tokens.filter((t) => t.length >= 2);
      if (meaningful.length >= 2 && meaningful.every((t) => wordBoundIncludes(nameBlob, t))) {
        score += 40;
      }

      return { id: p.id, score };
    })
    .filter((x) => x.score >= 10)
    .sort((a, b) => b.score - a.score);

  return scored;
}

const RESULT_LIMIT = 24;
/** Minimum local score to keep a product in hybrid results. */
const MIN_KEEP_SCORE = 18;
/** Strong enough for instant exact return (SKU / identity / prefix). */
const STRONG_SCORE = 100;
const BM25_K1 = 1.5;
const BM25_B = 0.75;
const RRF_K = 60;

function looksLikeChatNotSearch(q: string): boolean {
  const t = q.trim().toLowerCase();
  if (t.length < 2) return true;
  if (
    /^(hi|hello|hey|yo|salam|thanks|thank you|ok|okay|bye|چۆنی|سڵام|سلام|مرحبا|شكرا|ممنون|سوپاس|چاکم|چۆنیت)\b/i.test(
      t
    )
  ) {
    return true;
  }
  if (/\b(how are you|what can you do|who are you|tell me a joke|chat with me)\b/i.test(t)) {
    return true;
  }
  return false;
}

function tokenizeBm25(s: string): string[] {
  return norm(s)
    .split(/\s+/)
    .filter((t) => t.length >= 2);
}

function docTokens(p: CatalogSearchRow): string[] {
  return tokenizeBm25(
    [
      p.searchDocument,
      p.name,
      p.nameCkb,
      p.nameAr,
      p.sku,
      p.brand,
      p.category,
      p.colors,
      p.size,
      p.model,
      p.type,
      p.summary
    ]
      .filter(Boolean)
      .join(' ')
  );
}

/** Okapi BM25 over catalog text fields (no generative model). */
export function bm25Rank(
  q: string,
  catalog: CatalogSearchRow[]
): Array<{ id: string; score: number }> {
  const qTokens = tokenizeBm25(q);
  if (!qTokens.length || !catalog.length) return [];
  const docs = catalog.map((p) => ({ id: p.id, tokens: docTokens(p) }));
  const N = docs.length;
  const df = new Map<string, number>();
  for (const d of docs) {
    for (const t of new Set(d.tokens)) {
      df.set(t, (df.get(t) || 0) + 1);
    }
  }
  const avgdl = docs.reduce((s, d) => s + d.tokens.length, 0) / Math.max(1, N);
  const scored = docs
    .map((d) => {
      const tfMap = new Map<string, number>();
      for (const t of d.tokens) tfMap.set(t, (tfMap.get(t) || 0) + 1);
      let score = 0;
      for (const t of qTokens) {
        const tf = tfMap.get(t) || 0;
        if (!tf) continue;
        const n = df.get(t) || 0;
        const idf = Math.log((N - n + 0.5) / (n + 0.5) + 1);
        const denom = tf + BM25_K1 * (1 - BM25_B + BM25_B * (d.tokens.length / Math.max(1, avgdl)));
        score += idf * ((tf * (BM25_K1 + 1)) / denom);
      }
      return { id: d.id, score };
    })
    .filter((x) => x.score > 0)
    .sort((a, b) => b.score - a.score);
  return scored;
}

/** Reciprocal Rank Fusion — merge BM25 + lexical + vector lists. */
export function rrfMerge(rankedLists: string[][], limit = RESULT_LIMIT): string[] {
  const scores = new Map<string, number>();
  for (const list of rankedLists) {
    list.forEach((id, i) => {
      scores.set(id, (scores.get(id) || 0) + 1 / (RRF_K + i + 1));
    });
  }
  return [...scores.entries()]
    .sort((a, b) => b[1] - a[1])
    .slice(0, limit)
    .map((e) => e[0]);
}

function searchAiExpandEnabled(): boolean {
  // Lazy import avoided — env is sync. Read from process for tree-shake safety in tests.
  const flag = String(process.env.SEARCH_AI_EXPAND ?? '0')
    .trim()
    .toLowerCase();
  return flag === '1' || flag === 'true' || flag === 'on' || flag === 'yes';
}

/**
 * Multilingual catalog search (ckb / ar / en).
 * Default: classical hybrid — lexicon synonyms + BM25 + optional local embeddings + RRF.
 * Optional Gemini expand only when SEARCH_AI_EXPAND=1 (slow; prefer AI chatbot instead).
 */
export async function aiRankProducts(
  q: string,
  catalog: CatalogSearchRow[]
): Promise<{
  ids: string[];
  rewrittenQuery: string;
  mode: 'ai' | 'keyword' | 'related' | 'semantic' | 'exact' | 'empty' | 'hybrid' | 'fuzzy';
  suggestions: string[];
  intent: SearchIntent;
}> {
  let needle = q;
  let expandRewritten = '';
  let usedAiExpand = false;

  // Always fold dialect search aliases (Kurmanji Latin, etc.) — local, free.
  // Skip aliases that only restate the query (e.g. Zamzam → zamzam) so we don't
  // turn a clean title match into "zamzam zamzam" and miss includes().
  try {
    const { expandDialectSearchAliases } = await import('./kurdishDialects.js');
    const fold = (s: string) =>
      String(s || '')
        .toLowerCase()
        .normalize('NFKC')
        .replace(/[^\p{L}\p{N}\s]/gu, ' ')
        .replace(/\s+/g, ' ')
        .trim();
    const qFold = fold(q);
    const qTok = new Set(qFold.split(/\s+/).filter((t) => t.length >= 2));
    const aliases = expandDialectSearchAliases(q).filter((a) => {
      const f = fold(a);
      if (!f || f === qFold) return false;
      if (qTok.has(f)) return false;
      return true;
    });
    if (aliases.length) {
      needle = `${q} ${aliases.join(' ')}`.trim();
    }
  } catch {
    /* ignore */
  }

  if (searchAiExpandEnabled()) {
    const { geminiExpandSearchQuery, mergeSearchExpand } = await import(
      './searchGeminiExpand.js'
    );
    // Never block shopper search long — race a short timeout.
    const expand = await Promise.race([
      geminiExpandSearchQuery(q),
      new Promise<null>((resolve) => setTimeout(() => resolve(null), 1800))
    ]);
    needle = mergeSearchExpand(q, expand);
    expandRewritten = expand?.rewritten || '';
    usedAiExpand = Boolean(expand);
  }

  const { liteMultilingualRank } = await import('./liteSearchAi.js');
  const ranked = await liteMultilingualRank(needle, catalog, {
    bm25Rank,
    buildSuggestions: buildSearchSuggestions,
    looksLikeChat: looksLikeChatNotSearch
  });
  return {
    ...ranked,
    rewrittenQuery: expandRewritten || ranked.rewrittenQuery || q,
    mode:
      usedAiExpand && ranked.ids.length
        ? ranked.mode === 'empty'
          ? 'empty'
          : 'ai'
        : ranked.mode
  };
}

/** Build Prisma OR clauses for powerful multi-token search. */
export function buildProductSearchOr(q: string): any[] {
  const tokens = expandSearchTokens(q);
  const terms = tokens.length ? tokens.filter((t) => t.length >= 2).slice(0, 12) : [q];
  // Product.sku moved to ProductVariant — search barcode + variant SKUs instead.
  // Do NOT search `category` here: synonym expand("phone") would match every
  // "Phone Accessories" row and drown real phone/title hits.
  const fields = [
    'nameEn',
    'nameCkb',
    'nameAr',
    'brand',
    'barcode',
    'colors',
    'productType',
    'productModel',
    'size',
    'summary',
    'searchDocument'
  ] as const;

  // Match if ANY strong term hits ANY field (recall). Ranking happens client/AI side.
  const or: any[] = [];
  for (const term of terms) {
    for (const field of fields) {
      or.push({ [field]: { contains: term, mode: 'insensitive' } });
    }
    or.push({
      variants: { some: { sku: { contains: term, mode: 'insensitive' } } }
    });
  }
  // Also full phrase
  if (q.trim().length >= 2) {
    const phrase = q.trim();
    for (const field of fields) {
      or.push({ [field]: { contains: phrase, mode: 'insensitive' } });
    }
    or.push({
      variants: { some: { sku: { contains: phrase, mode: 'insensitive' } } }
    });
  }
  // Phone concept → exact Smartphones leaf only (never "Phone Accessories").
  const phoneHit = terms.some((t) =>
    ['phone', 'smartphone', 'iphone', 'موبایل', 'مۆبایل', 'تەلەفۆن', 'هاتف', 'جوال'].includes(
      String(t).toLowerCase()
    )
  );
  if (phoneHit) {
    or.push({ category: { equals: 'Smartphones', mode: 'insensitive' } });
  }
  return or;
}
