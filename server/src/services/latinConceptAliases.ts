/**
 * Latin (romanized) shopper spellings ↔ marketplace concepts.
 *
 * Rules (permanent — docs/ai-local.md):
 * 1. Every concept surfaces (en/ckb/ar/latin) are indexed + auto-Latin of Arabic script.
 * 2. Concept registry is the source of truth (`conceptLexicon/`).
 * 3. Search must NEVER call free Google Translate — only this index + lexicon.
 */
import {
  buildFlatLatinAliases,
  conceptAllForms,
  getConceptLexicon,
  getConceptSurfaces,
  lookupConceptBySurface,
  normalizeLexiconSurface,
  resetConceptLexicon,
  resolveConceptId
} from './conceptLexicon/index.js';

/**
 * Hand-curated colloquial Latin map (derived from concept registry).
 * Kept for docs / gradual migration; prefer concept registry latin[].
 */
export const LATIN_CONCEPT_ALIASES: Record<string, string[]> = new Proxy(
  {} as Record<string, string[]>,
  {
    get(_t, prop: string | symbol) {
      if (typeof prop !== 'string') return undefined;
      return buildFlatLatinAliases()[prop];
    },
    ownKeys() {
      return Reflect.ownKeys(buildFlatLatinAliases());
    },
    getOwnPropertyDescriptor(_t, prop) {
      const flat = buildFlatLatinAliases();
      if (typeof prop === 'string' && prop in flat) {
        return { configurable: true, enumerable: true, value: flat[prop] };
      }
      return undefined;
    },
    has(_t, prop) {
      return typeof prop === 'string' && prop in buildFlatLatinAliases();
    }
  }
);

/** Arabic/Kurdish script → rough Latin (IQ shopper style). */
export function arabicScriptToLatin(raw: string): string {
  const map: Record<string, string> = {
    ا: 'a',
    أ: 'a',
    إ: 'i',
    آ: 'a',
    ب: 'b',
    پ: 'p',
    ت: 't',
    ث: 'th',
    ج: 'j',
    چ: 'ch',
    ح: 'h',
    خ: 'x',
    د: 'd',
    ذ: 'dh',
    ر: 'r',
    ڕ: 'r',
    ز: 'z',
    ژ: 'zh',
    س: 's',
    ش: 'sh',
    ص: 's',
    ض: 'd',
    ط: 't',
    ظ: 'z',
    ع: 'a',
    غ: 'gh',
    ف: 'f',
    ڤ: 'v',
    ق: 'q',
    ك: 'k',
    ک: 'k',
    گ: 'g',
    ل: 'l',
    ڵ: 'l',
    م: 'm',
    ن: 'n',
    ه: 'h',
    ھ: 'h',
    ە: 'e',
    و: 'w',
    ۆ: 'o',
    وو: 'u',
    ی: 'y',
    ي: 'y',
    ێ: 'e',
    ى: 'y',
    ء: '',
    ؤ: 'o',
    ئ: '',
    ة: 'a',
    ـ: ''
  };
  let s = String(raw || '').normalize('NFC');
  s = s.replace(/وو/g, 'u');
  let out = '';
  for (const ch of s) {
    if (map[ch] !== undefined) out += map[ch];
    else if (/[A-Za-z0-9]/.test(ch)) out += ch.toLowerCase();
    else if (/\s/.test(ch)) out += ' ';
  }
  return out.replace(/\s+/g, ' ').trim();
}

/** Fold + compact Latin (spaces out, kh→x). */
export function latinCompact(s: string): string {
  return String(s || '')
    .toLowerCase()
    .normalize('NFKC')
    .replace(/[''`ʼ']/g, '')
    .replace(/kh/g, 'x')
    .replace(/gh/g, 'g')
    .replace(/ê/g, 'e')
    .replace(/î/g, 'i')
    .replace(/û/g, 'u')
    .replace(/ç/g, 'c')
    .replace(/ş/g, 's')
    .replace(/[^\p{L}\p{N}]+/gu, '')
    .trim();
}

/**
 * Vowel-stripped skeleton for IQ Latin spellings
 * (lapekrdn ≈ lpekrdn ≈ لپەکردن → lpkrdn).
 */
export function latinSkeleton(s: string): string {
  return latinCompact(s).replace(/[aeiouy]+/g, '');
}

/** Levenshtein distance capped (for short shopper typos). */
export function editDistance(a: string, b: string, max = 3): number {
  const s = String(a || '');
  const t = String(b || '');
  if (s === t) return 0;
  if (!s.length || !t.length) return Math.max(s.length, t.length);
  if (Math.abs(s.length - t.length) > max) return max + 1;
  const prev = new Array(t.length + 1);
  const cur = new Array(t.length + 1);
  for (let j = 0; j <= t.length; j++) prev[j] = j;
  for (let i = 1; i <= s.length; i++) {
    cur[0] = i;
    let rowMin = cur[0];
    for (let j = 1; j <= t.length; j++) {
      const cost = s[i - 1] === t[j - 1] ? 0 : 1;
      cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost);
      if (cur[j] < rowMin) rowMin = cur[j];
    }
    if (rowMin > max) return max + 1;
    for (let j = 0; j <= t.length; j++) prev[j] = cur[j];
  }
  return prev[t.length];
}

/** Mostly Latin letters (romanized Kurdish/Arabic), not Arabic script. */
export function looksLikeLatinRomanization(q: string): boolean {
  const raw = String(q || '').trim();
  if (!raw || /[\u0600-\u06FF]/.test(raw)) return false;
  const letters = raw.replace(/[^A-Za-zÀ-ÿ]/g, '');
  const compact = raw.replace(/\s+/g, '');
  if (letters.length < 3) return false;
  return letters.length / Math.max(1, compact.length) >= 0.75;
}

let _latinIndex: Map<string, string> | null = null;

function addSurface(m: Map<string, string>, surface: string, concept: string) {
  const folded = normalizeLexiconSurface(surface);
  if (folded.length >= 2) m.set(folded, concept);
  const c = latinCompact(surface);
  if (c.length >= 3) m.set(c, concept);
  const sk = latinSkeleton(surface);
  if (sk.length >= 4) m.set(`~${sk}`, concept);
  if (/[\u0600-\u06FF]/.test(surface)) {
    const lat = arabicScriptToLatin(surface);
    if (lat.length >= 3) {
      m.set(lat.toLowerCase(), concept);
      const lc = latinCompact(lat);
      if (lc.length >= 3) m.set(lc, concept);
      const lsk = latinSkeleton(lat);
      if (lsk.length >= 4) m.set(`~${lsk}`, concept);
    }
  }
}

function buildLatinIndex(): Map<string, string> {
  if (_latinIndex) return _latinIndex;
  const m = new Map<string, string>();
  const lexicon = getConceptLexicon();

  for (const [id, surfaces] of Object.entries(lexicon)) {
    const concept = resolveConceptId(id);
    addSurface(m, id, concept);
    for (const f of conceptAllForms(concept)) addSurface(m, f, concept);
    for (const f of surfaces.latin) addSurface(m, f, concept);
  }
  _latinIndex = m;
  return m;
}

/** Invalidate cache after hot lexicon edits (tests). */
export function resetLatinConceptIndex(): void {
  _latinIndex = null;
  resetConceptLexicon();
}

/**
 * Resolve shopper query → concept keys.
 * Prefers exact compact/folded hits; contains-match only for long surfaces (≥5).
 */
export function resolveQueryConcepts(q: string): string[] {
  const idx = buildLatinIndex();
  const raw = String(q || '').trim();
  if (!raw) return [];
  const out = new Set<string>();

  const add = (c: string | null | undefined) => {
    if (c) out.add(resolveConceptId(c));
  };

  // Direct registry HashMap (normalized en/ckb/ar/latin)
  add(lookupConceptBySurface(raw));

  const compact = latinCompact(raw);
  if (compact.length >= 3 && idx.has(compact)) add(idx.get(compact));

  const folded = normalizeLexiconSurface(raw);
  if (folded.length >= 2 && idx.has(folded)) add(idx.get(folded));

  const sk = latinSkeleton(raw);
  if (sk.length >= 4 && idx.has(`~${sk}`)) add(idx.get(`~${sk}`));

  for (const part of folded.split(/\s+/)) {
    if (part.length < 2) continue;
    add(lookupConceptBySurface(part));
    const c = latinCompact(part);
    if (c.length >= 3 && idx.has(c)) add(idx.get(c));
    if (idx.has(part)) add(idx.get(part));
    const psk = latinSkeleton(part);
    if (psk.length >= 4 && idx.has(`~${psk}`)) add(idx.get(`~${psk}`));
  }

  // Phrase contains: only when alias is long enough (avoids short false hits).
  if (compact.length >= 5) {
    for (const [surface, concept] of idx) {
      if (surface.length < 5 || surface.startsWith('~')) continue;
      if (/[\u0600-\u06FF]/.test(surface)) continue;
      if (compact.includes(surface)) add(concept);
    }
  }

  // Fuzzy: unknown Latin typo → nearest Latin surface (edit ≤ 2, length ≥ 5).
  // Guard with skeleton + first-letter checks so "zamzam" never becomes "hamam"/bathroom.
  if (!out.size && looksLikeLatinRomanization(raw) && compact.length >= 5) {
    let bestConcept = '';
    let bestDist = 3;
    let bestSurface = '';
    const qSk = latinSkeleton(raw);
    for (const [surface, concept] of idx) {
      if (surface.startsWith('~') || /[\u0600-\u06FF]/.test(surface)) continue;
      if (surface.length < 5) continue;
      if (Math.abs(surface.length - compact.length) > 2) continue;
      const d = editDistance(compact, surface, 2);
      if (d < bestDist) {
        bestDist = d;
        bestConcept = concept;
        bestSurface = surface;
      }
    }
    if (bestConcept && bestDist <= 2 && bestSurface) {
      const sSk = latinSkeleton(bestSurface);
      const skDist = editDistance(qSk, sSk, 2);
      const sameStart =
        compact.charAt(0).toLowerCase() === bestSurface.charAt(0).toLowerCase();
      // Require close consonant skeleton AND (shared start letter or near-exact).
      if (skDist <= 1 && (sameStart || bestDist <= 1)) add(bestConcept);
    }
  }

  return [...out];
}

/** Canonical labels — latin Kurdish → Kurdish → Arabic → English. */
export function conceptTrilingual(concept: string): {
  latin: string;
  en: string;
  ckb: string;
  ar: string;
} {
  const id = resolveConceptId(concept);
  const s = getConceptSurfaces(id);
  if (!s) return { latin: id, en: id, ckb: id, ar: id };
  return {
    latin: s.latin[0] || id,
    ckb: s.ckb[0] || id,
    ar: s.ar[0] || id,
    en: s.en[0] || id
  };
}

/** Search surfaces in read order: latin → ckb → ar → en (+ auto-Latin of Arabic script). */
export function conceptSearchForms(concept: string): string[] {
  const id = resolveConceptId(concept);
  const s = getConceptSurfaces(id);
  const ordered: string[] = [];
  if (s) {
    ordered.push(...s.latin, ...s.ckb, ...s.ar, ...s.en);
  } else {
    ordered.push(...conceptAllForms(id));
  }
  const auto: string[] = [];
  for (const f of ordered) {
    if (/[\u0600-\u06FF]/.test(f)) {
      const lat = arabicScriptToLatin(f);
      if (lat.length >= 3) auto.push(lat);
    }
  }
  // latin first (incl. auto), then script forms already in ordered
  return [
    ...new Set(
      [id, ...(s?.latin || []), ...auto, ...ordered]
        .map((x) => String(x || '').trim())
        .filter(Boolean)
    )
  ];
}
