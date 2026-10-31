/**
 * Multilingual search (ckb / ar / en).
 * Unicode fold + marketplace lexicon + Latin romanization aliases (no network for query expand).
 * Descriptive NL → local ONNX dense retrieval (see localEmbedder.ts).
 */
import { MARKETPLACE_LEXICON } from './marketplaceLexicon.js';
import {
  resolveQueryConcepts,
  conceptSearchForms,
  conceptTrilingual,
  latinCompact,
  latinSkeleton,
  looksLikeLatinRomanization
} from './latinConceptAliases.js';
import { lookupConceptBySurface } from './conceptLexicon/index.js';
import type { CatalogSearchRow, SearchIntent } from './productI18n.js';
import { localEmbeddingsEnabled } from './localEmbedder.js';
import { semanticTopK } from './searchIndex.js';
import { geminiConfigured } from './geminiClient.js';

const RESULT_LIMIT = 24;
const EXPAND_TTL_MS = 10 * 60_000;
const EXPAND_MAX = 500;

/** Bidirectional marketplace lexicon — en / ckb / ar retail terms. */
const LEXICON = MARKETPLACE_LEXICON;

type ExpandCache = {
  at: number;
  latin: string;
  ckb: string;
  ar: string;
  en: string;
  keywords: string[];
};
const expandCache = new Map<string, ExpandCache>();

/** True when local Gemini (g4f) proxy is enabled for search expand. */
export function liteAiEnabled(): boolean {
  return geminiConfigured();
}

/** Lexicon / Latin aliases always available for search expand. */
export function localExpandEnabled(): boolean {
  return Object.keys(LEXICON).length > 0;
}

/** Aggressive fold for ckb/ar/en marketplace text. */
export function foldText(s: string): string {
  return String(s || '')
    .toLowerCase()
    .normalize('NFKC')
    .replace(/\u0640/g, '') // tatweel
    .replace(/[\u0622\u0623\u0625\u0671]/g, '\u0627')
    .replace(/[\u0649\u06CC\u06D2]/g, '\u064A')
    .replace(/\u0629/g, '\u0647')
    .replace(/[\u06D5\u06BE\u06C1\u06C2]/g, '\u0647')
    .replace(/[\u0695\u0692]/g, '\u0631') // ڕ/ڒ → ر (loose)
    .replace(/[\u06A4]/g, '\u0641') // ڤ → ف (loose matching)
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0))
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function tokenize(s: string): string[] {
  return foldText(s)
    .split(/\s+/)
    .filter((t) => t.length >= 1);
}

function charTrigrams(s: string): Set<string> {
  const t = foldText(s).replace(/\s+/g, '');
  const out = new Set<string>();
  if (t.length < 3) {
    if (t) out.add(t);
    return out;
  }
  for (let i = 0; i <= t.length - 3; i++) out.add(t.slice(i, i + 3));
  return out;
}

function jaccard(a: Set<string>, b: Set<string>): number {
  if (!a.size || !b.size) return 0;
  let inter = 0;
  for (const x of a) if (b.has(x)) inter++;
  return inter / (a.size + b.size - inter);
}

/** Expand query tokens via exact concept surfaces (never substring cross-hits). */
export function expandLiteTokens(q: string): string[] {
  const raw = tokenize(q);
  const out = new Set<string>();
  const compactQ = latinCompact(q);
  if (compactQ.length >= 2) out.add(compactQ);
  for (const t of raw) {
    if (t.length >= 2) out.add(t);
    const tc = latinCompact(t);
    if (tc.length >= 2) out.add(tc);
  }

  const addConcept = (concept: string) => {
    out.add(concept);
    for (const form of conceptSearchForms(concept)) {
      const fs = foldText(form);
      if (fs.length >= 2) out.add(fs);
      const fc = latinCompact(form);
      if (fc.length >= 2) out.add(fc);
    }
  };

  for (const concept of resolveQueryConcepts(q)) {
    addConcept(concept);
  }

  // Exact HashMap lookup only — no f.includes(t) (that mapped qadam→qada→sofa).
  for (const t of [...out]) {
    if (t.length < 2) continue;
    const hit =
      lookupConceptBySurface(t) ||
      lookupConceptBySurface(latinCompact(t)) ||
      null;
    if (hit) addConcept(hit);
  }

  return [...out].slice(0, 48);
}

function detectIntent(tokens: string[], q: string): SearchIntent {
  const intent: SearchIntent = {
    colors: [],
    categories: [],
    brands: [],
    wantsDeal: false,
    wantsVip: false
  };
  const colorKeys = ['green', 'gold', 'white', 'black'];
  const folded = foldText(q);
  for (const c of colorKeys) {
    if (tokens.includes(c) || folded.includes(foldText(c))) intent.colors.push(c);
  }
  // Categories only from resolved concepts / exact token = concept id (not alias pollution).
  for (const c of resolveQueryConcepts(q)) {
    if (!intent.categories.includes(c)) intent.categories.push(c);
  }
  if (tokens.includes('cheap') || /داشکان|عرض|sale|deal|cheap/i.test(q)) intent.wantsDeal = true;
  if (tokens.includes('luxury') || /\bvip\b/i.test(q)) intent.wantsVip = true;
  return intent;
}

/**
 * Expand shopper query into en + ckb + ar + keywords via local lexicon / Latin aliases.
 */
export async function expandQueryTrilingual(q: string): Promise<ExpandCache | null> {
  const key = foldText(q);
  const hit = expandCache.get(key);
  if (hit && Date.now() - hit.at < EXPAND_TTL_MS) return hit;

  const fromLocal = await expandQueryLocalFree(q);
  if (fromLocal) {
    putExpandCache(key, fromLocal);
    return fromLocal;
  }
  return null;
}

function putExpandCache(key: string, entry: ExpandCache) {
  if (expandCache.size >= EXPAND_MAX) {
    const first = expandCache.keys().next().value;
    if (first) expandCache.delete(first);
  }
  expandCache.set(key, { ...entry, at: Date.now() });
}

/** Lexicon / Latin-romanization expand only — never free-GT for search (avoids junk like "Islamic wall art"). */
async function expandQueryLocalFree(q: string): Promise<ExpandCache | null> {
  const src = String(q || '').trim().slice(0, 80);
  if (!src || !localExpandEnabled()) return null;

  const concepts = resolveQueryConcepts(src);
  if (concepts.length) {
    const primary = concepts[0];
    const tri = conceptTrilingual(primary);
    const forms = conceptSearchForms(primary);
    const keywords = [
      ...concepts,
      ...forms.map((f) => foldText(f)).filter((f) => f.length >= 2)
    ].slice(0, 24);
    return {
      at: Date.now(),
      latin: tri.latin,
      ckb: tri.ckb,
      ar: tri.ar,
      en: tri.en,
      keywords: [...new Set(keywords)]
    };
  }

  // No known retail concept — expand with local tokens only (no network translate).
  const lexTokens = expandLiteTokens(src);
  if (!lexTokens.length) return null;
  return {
    at: Date.now(),
    latin: src,
    ckb: src,
    ar: src,
    en: src,
    keywords: lexTokens.slice(0, 12)
  };
}

function productBlob(p: CatalogSearchRow): string {
  // Read order for matching: latin-ish model/sku → Kurdish → Arabic → English
  return [
    p.model,
    p.sku,
    p.nameCkb,
    p.nameAr,
    p.name,
    p.brand,
    p.category,
    p.type,
    p.colors,
    p.size,
    p.summary,
    p.searchDocument
  ]
    .filter(Boolean)
    .join(' ');
}

/**
 * Natural-language product descriptions (multi-word, lengthy) — prefer dense retrieval
 * when lexicon confidence is low. Short slang stays lexicon/empty policy.
 */
export function looksLikeDescriptiveQuery(q: string): boolean {
  const t = String(q || '').trim();
  if (t.length < 16) return false;
  const words = foldText(t)
    .split(/\s+/)
    .filter((w) => w.length >= 2);
  return words.length >= 3;
}

function scoreOne(
  p: CatalogSearchRow,
  needle: string,
  tokens: string[],
  qTrigrams: Set<string>,
  intent: SearchIntent,
  opts?: {
    conceptForms?: string[];
    conceptPrepared?: Array<{ f: string; fc: string; fsk: string; short: boolean }>;
    strictConcept?: boolean;
  }
): number {
  const nameEn = foldText(p.name);
  const nameCkb = foldText(p.nameCkb);
  const nameAr = foldText(p.nameAr);
  const brand = foldText(p.brand);
  const cat = foldText(p.category);
  const sku = foldText(p.sku);
  const blob = foldText(productBlob(p));
  const names = `${nameEn} ${nameCkb} ${nameAr}`;
  const blobCompact = latinCompact(blob);
  const blobSkeleton = latinSkeleton(blob);
  let score = 0;

  if (!needle && !tokens.length) return 0;

  const prepared =
    opts?.conceptPrepared ||
    (opts?.conceptForms || [])
      .map(foldText)
      .filter((f) => f.length >= 2)
      .map((f) => ({
        f,
        fc: latinCompact(f),
        fsk: latinSkeleton(f),
        short: f.length <= 5
      }));
  let conceptHit = false;
  const nameTok = new Set(names.split(/\s+/).filter(Boolean));
  const blobTok = new Set(blob.split(/\s+/).filter(Boolean));
  for (const { f, fc, fsk, short } of prepared) {
    const textHit = short
      ? nameTok.has(f) || blobTok.has(f)
      : names.includes(f) || blob.includes(f);
    const compactHit = short
      ? fc.length >= 3 &&
        [...nameTok, ...blobTok].some((tok) => latinCompact(tok) === fc)
      : fc.length >= 3 &&
        (blobCompact.includes(fc) || latinCompact(names).includes(fc));
    const skHit = !short && fsk.length >= 4 && blobSkeleton.includes(fsk);
    if (textHit || compactHit || skHit) {
      conceptHit = true;
      score += f.length >= 5 ? 95 : 70;
    }
  }
  if (opts?.strictConcept && prepared.length && !conceptHit) {
    return 0;
  }

  if (needle) {
    const nCompact = latinCompact(needle);
    const nSk = latinSkeleton(needle);
    const needleWords = needle.split(/\s+/).filter((w) => w.length >= 2);
    const nameHit =
      names.includes(needle) ||
      (nCompact.length >= 3 && latinCompact(names).includes(nCompact)) ||
      needleWords.some(
        (w) =>
          names.includes(w) ||
          (latinCompact(w).length >= 3 && latinCompact(names).includes(latinCompact(w)))
      );
    const blobHit =
      blob.includes(needle) ||
      (nCompact.length >= 3 && blobCompact.includes(nCompact)) ||
      needleWords.some(
        (w) =>
          blob.includes(w) ||
          (latinCompact(w).length >= 3 && blobCompact.includes(latinCompact(w)))
      );
    if (nameEn === needle || nameCkb === needle || nameAr === needle || sku === needle) score += 220;
    else if (nameEn.startsWith(needle) || nameCkb.startsWith(needle) || nameAr.startsWith(needle))
      score += 150;
    else if (nameHit) score += 120;
    else if (blobHit) score += 60;
    else if (nSk.length >= 5 && blobSkeleton.includes(nSk)) score += 55;
  }

  for (const t of tokens) {
    if (t.length < 2) continue;
    const tc = latinCompact(t);
    const tsk = latinSkeleton(t);
    if (sku === t) score += 130;
    if (nameEn === t || nameCkb === t || nameAr === t) score += 95;
    if (brand === t) score += 45;
    if (cat === t) score += 40;
    if (names.includes(t) || (tc.length >= 3 && latinCompact(names).includes(tc)))
      score += t.length >= 4 ? 22 : 12;
    else if (blob.includes(t) || (tc.length >= 3 && blobCompact.includes(tc)))
      score += t.length >= 4 ? 8 : 4;
    else if (tsk.length >= 5 && blobSkeleton.includes(tsk)) score += 10;
  }

  // Trigrams are ONLY a tie-breaker when we already have a real token/name hit.
  // Never let trigrams alone invent product hits (caused random catalog noise).
  const beforeTri = score;
  if (!opts?.strictConcept && beforeTri > 0) {
    const tri = jaccard(qTrigrams, charTrigrams(names + ' ' + brand + ' ' + cat));
    if (tri >= 0.12) score += Math.round(tri * 40);
    else if (tri >= 0.06) score += Math.round(tri * 20);
  }

  for (const c of intent.colors) if (blob.includes(c)) score += 14;
  for (const c of intent.categories) if (blob.includes(c)) score += 18;

  const meaningful = tokens.filter((t) => t.length >= 2);
  if (meaningful.length >= 2 && meaningful.every((t) => names.includes(t) || blob.includes(t))) {
    score += 48;
  }

  return score;
}

export type LiteRankResult = {
  ids: string[];
  rewrittenQuery: string;
  mode: 'ai' | 'keyword' | 'related' | 'semantic' | 'exact' | 'empty' | 'hybrid' | 'fuzzy';
  suggestions: string[];
  intent: SearchIntent;
};

/**
 * Multilingual ranker used by storefront /ai-search (lexicon + Latin aliases).
 */
export async function liteMultilingualRank(
  q: string,
  catalog: CatalogSearchRow[],
  helpers: {
    bm25Rank: (q: string, catalog: CatalogSearchRow[]) => Array<{ id: string; score: number }>;
    buildSuggestions: (q: string, catalog: CatalogSearchRow[], limit?: number) => string[];
    looksLikeChat: (q: string) => boolean;
  }
): Promise<LiteRankResult> {
  const suggestions = helpers.buildSuggestions(q, catalog);
  if (helpers.looksLikeChat(q)) {
    return {
      ids: [],
      rewrittenQuery: q,
      mode: 'empty',
      suggestions,
      intent: { colors: [], categories: [], brands: [], wantsDeal: false, wantsVip: false }
    };
  }
  if (!catalog.length) {
    return {
      ids: [],
      rewrittenQuery: q,
      mode: 'empty',
      suggestions,
      intent: { colors: [], categories: [], brands: [], wantsDeal: false, wantsVip: false }
    };
  }

  const localTokens = expandLiteTokens(q);
  const intent = detectIntent(localTokens, q);
  const concepts = resolveQueryConcepts(q);
  for (const c of concepts) {
    if (!intent.categories.includes(c)) intent.categories.push(c);
  }
  const conceptForms = concepts.flatMap((c) => conceptSearchForms(c));
  const strictConcept = concepts.length > 0;
  const latinOnlyUnknown = looksLikeLatinRomanization(q) && !strictConcept;
  const conceptPrepared = [...new Set(conceptForms.map(foldText).filter((f) => f.length >= 2))].map(
    (f) => ({
      f,
      fc: latinCompact(f),
      fsk: latinSkeleton(f),
      short: f.length <= 5
    })
  );

  const expandPromise = expandQueryTrilingual(q);
  const needle = foldText(q);
  const qTri = charTrigrams(q);
  const scoreOpts = { conceptForms, conceptPrepared, strictConcept };
  // Unknown Latin: still keep strong title/SKU hits (was 48 and dropped "Zamzam"
  // when only token points scored ~22–40).
  const minScore = strictConcept ? 40 : latinOnlyUnknown ? 36 : 28;

  // Strict concept: cheap prefilter before full score (big catalogs).
  const pool =
    strictConcept && conceptPrepared.length
      ? catalog.filter((p) => {
          const hay = `${p.name} ${p.nameCkb} ${p.nameAr} ${p.category} ${p.type} ${p.searchDocument}`.toLowerCase();
          return conceptPrepared.some(({ f }) => f.length >= 3 && hay.includes(f));
        })
      : catalog;

  const localScored = pool
    .map((p) => ({
      id: p.id,
      score: scoreOne(p, needle, localTokens, qTri, intent, scoreOpts)
    }))
    .filter((x) => x.score >= minScore)
    .sort((a, b) => b.score - a.score);

  const expand = await expandPromise;
  let expandTokens = [...localTokens];
  let rewritten = localTokens.slice(0, 10).join(' ') || q;
  let usedExpand = false;

  if (expand) {
    usedExpand = true;
    const parts = [expand.latin, expand.ckb, expand.ar, expand.en, ...expand.keywords].filter(Boolean);
    rewritten = parts.slice(0, 8).join(' · ') || rewritten;
    for (const part of parts) {
      for (const t of expandLiteTokens(part)) expandTokens.push(t);
      const n = foldText(part);
      if (n.length >= 2) expandTokens.push(n);
    }
    expandTokens = [...new Set(expandTokens)].slice(0, 64);
  }

  let scored = localScored;
  // Skip second full-catalog pass for strict concepts (forms already in localTokens).
  if (usedExpand && expandTokens.length && !latinOnlyUnknown && !strictConcept) {
    const merged = new Map<string, number>();
    for (const row of localScored) merged.set(row.id, row.score);
    for (const p of catalog) {
      const s = scoreOne(p, needle, expandTokens, qTri, intent, scoreOpts);
      if (s < minScore) continue;
      merged.set(p.id, Math.max(merged.get(p.id) || 0, s + 8));
    }
    scored = [...merged.entries()]
      .map(([id, score]) => ({ id, score }))
      .sort((a, b) => b.score - a.score);
  }

  // Permanent policy: unknown short romanized slang with no strong hit → empty (never guess).
  // Descriptive multi-word NL may still use local dense retrieval below.
  const descriptive = looksLikeDescriptiveQuery(q);
  if (latinOnlyUnknown && !scored.length && !descriptive) {
    return {
      ids: [],
      rewrittenQuery: q,
      mode: 'empty',
      suggestions,
      intent
    };
  }

  const exactIds = scored.filter((r) => r.score >= 110).map((r) => r.id).slice(0, RESULT_LIMIT);
  if (exactIds.length >= 1 && strictConcept) {
    return {
      ids: dedupe(exactIds.length >= 3 ? exactIds : scored.map((r) => r.id).slice(0, RESULT_LIMIT)),
      rewrittenQuery: rewritten,
      mode: 'exact',
      suggestions,
      intent
    };
  }
  if (exactIds.length >= 3) {
    return {
      ids: dedupe(exactIds),
      rewrittenQuery: rewritten,
      mode: usedExpand ? 'hybrid' : 'exact',
      suggestions,
      intent
    };
  }

  const lexicalIds = scored
    .filter((r) => r.score >= minScore)
    .map((r) => r.id)
    .slice(0, RESULT_LIMIT * 2);

  // BM25 only when we already have lexical hits — never alone on unknown Latin.
  const bm25Ids =
    strictConcept || latinOnlyUnknown || !lexicalIds.length
      ? []
      : helpers
          .bm25Rank(expandTokens.slice(0, 12).join(' ') || q, catalog)
          .slice(0, RESULT_LIMIT * 2)
          .map((r) => r.id);

  // Dense path: descriptive NL or weak lexical recall (local ONNX only).
  let semanticIds: string[] = [];
  const wantSemantic =
    localEmbeddingsEnabled() &&
    !strictConcept &&
    (descriptive || (!lexicalIds.length && !latinOnlyUnknown) || (descriptive && latinOnlyUnknown));
  if (wantSemantic) {
    try {
      const sem = await semanticTopK(q, catalog, RESULT_LIMIT, descriptive ? 0.30 : 0.34);
      semanticIds = sem.map((r) => r.id);
    } catch (err) {
      console.warn('[liteSearchAi] semanticTopK failed', err);
    }
  }

  const fuseLists =
    strictConcept || (latinOnlyUnknown && !descriptive)
      ? [exactIds, lexicalIds]
      : semanticIds.length
        ? [exactIds, lexicalIds, bm25Ids, semanticIds].filter((l) => l.length)
        : strictConcept || latinOnlyUnknown
          ? [exactIds, lexicalIds]
          : [exactIds, lexicalIds, bm25Ids];

  const fused = rrfFuse(fuseLists, RESULT_LIMIT);
  if (fused.length) {
    const mode = semanticIds.length && !lexicalIds.length
      ? 'semantic'
      : semanticIds.length && lexicalIds.length
        ? 'hybrid'
        : usedExpand
          ? 'hybrid'
          : exactIds.length
            ? 'exact'
            : 'keyword';
    return { ids: dedupe(fused), rewrittenQuery: rewritten, mode, suggestions, intent };
  }

  if (semanticIds.length) {
    return {
      ids: dedupe(semanticIds.slice(0, RESULT_LIMIT)),
      rewrittenQuery: rewritten,
      mode: 'semantic',
      suggestions,
      intent
    };
  }

  if (lexicalIds.length) {
    return {
      ids: dedupe(lexicalIds.slice(0, RESULT_LIMIT)),
      rewrittenQuery: rewritten,
      mode: usedExpand ? 'hybrid' : 'keyword',
      suggestions,
      intent
    };
  }

  return {
    ids: [],
    rewrittenQuery: rewritten,
    mode: 'empty',
    suggestions,
    intent
  };
}

function dedupe(ids: string[]): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const id of ids) {
    if (!id || seen.has(id)) continue;
    seen.add(id);
    out.push(id);
  }
  return out;
}

function rrfFuse(lists: string[][], limit: number): string[] {
  const scores = new Map<string, number>();
  const K = 60;
  for (const list of lists) {
    list.forEach((id, i) => {
      scores.set(id, (scores.get(id) || 0) + 1 / (K + i + 1));
    });
  }
  return [...scores.entries()]
    .sort((a, b) => b[1] - a[1])
    .slice(0, limit)
    .map((e) => e[0]);
}
