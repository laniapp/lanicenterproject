/**
 * Concept lexicon registry — in-memory HashMap of all surfaces → conceptId.
 * Optional overlay: server/data/concept-lexicon.extra.json
 *
 * Overlay shape:
 * {
 *   "concepts": {
 *     "footwear": { "en": ["…"], "ckb": ["…"], "ar": ["…"], "latin": ["…"] }
 *   },
 *   "aliases": { "shoes": "footwear" }
 * }
 */
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { BUILTIN_CONCEPT_LEXICON, CONCEPT_ID_ALIASES } from './builtin.js';
import { normalizeLexiconSurface } from './normalize.js';
import {
  flattenConceptSurfaces,
  type ConceptLexicon,
  type ConceptSurfaces
} from './types.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EXTRA_PATH = path.join(__dirname, '../../../data/concept-lexicon.extra.json');

type ExtraFile = {
  concepts?: ConceptLexicon;
  aliases?: Record<string, string>;
};

function emptySurfaces(): ConceptSurfaces {
  return { en: [], ckb: [], ar: [], latin: [] };
}

function mergeSurfaces(a: ConceptSurfaces, b: Partial<ConceptSurfaces>): ConceptSurfaces {
  const uniq = (xs: string[]) => [...new Set(xs.map((x) => String(x || '').trim()).filter(Boolean))];
  return {
    en: uniq([...(a.en || []), ...((b.en as string[]) || [])]),
    ckb: uniq([...(a.ckb || []), ...((b.ckb as string[]) || [])]),
    ar: uniq([...(a.ar || []), ...((b.ar as string[]) || [])]),
    latin: uniq([...(a.latin || []), ...((b.latin as string[]) || [])])
  };
}

function loadExtraFile(): ExtraFile {
  try {
    if (!fs.existsSync(EXTRA_PATH)) return {};
    const raw = JSON.parse(fs.readFileSync(EXTRA_PATH, 'utf8'));
    if (!raw || typeof raw !== 'object') return {};
    return raw as ExtraFile;
  } catch (err) {
    console.warn('[conceptLexicon] failed to load extra file', EXTRA_PATH, err);
    return {};
  }
}

let _lexicon: ConceptLexicon | null = null;
let _aliases: Record<string, string> | null = null;
/** Normalized surface → canonical concept id */
let _surfaceIndex: Map<string, string> | null = null;

function buildMergedLexicon(): { lexicon: ConceptLexicon; aliases: Record<string, string> } {
  const extra = loadExtraFile();
  const lexicon: ConceptLexicon = {};
  for (const [id, surfaces] of Object.entries(BUILTIN_CONCEPT_LEXICON)) {
    lexicon[id] = mergeSurfaces(emptySurfaces(), surfaces);
  }
  for (const [id, surfaces] of Object.entries(extra.concepts || {})) {
    lexicon[id] = mergeSurfaces(lexicon[id] || emptySurfaces(), surfaces || {});
  }
  const aliases = { ...CONCEPT_ID_ALIASES, ...(extra.aliases || {}) };
  return { lexicon, aliases };
}

function canonicalId(id: string, aliases: Record<string, string>): string {
  let cur = id;
  const seen = new Set<string>();
  while (aliases[cur] && !seen.has(cur)) {
    seen.add(cur);
    cur = aliases[cur];
  }
  return cur;
}

function buildSurfaceIndex(lexicon: ConceptLexicon, aliases: Record<string, string>): Map<string, string> {
  const m = new Map<string, string>();
  const add = (surface: string, concept: string) => {
    const key = normalizeLexiconSurface(surface);
    if (key.length >= 2) m.set(key, concept);
  };

  for (const [id, surfaces] of Object.entries(lexicon)) {
    const concept = canonicalId(id, aliases);
    add(id, concept);
    for (const f of flattenConceptSurfaces(surfaces)) add(f, concept);
  }
  // Alias ids also resolve as themselves → canonical
  for (const [from, to] of Object.entries(aliases)) {
    const concept = canonicalId(to, aliases);
    add(from, concept);
  }
  return m;
}

function ensureLoaded() {
  if (_lexicon && _aliases && _surfaceIndex) return;
  const { lexicon, aliases } = buildMergedLexicon();
  _lexicon = lexicon;
  _aliases = aliases;
  _surfaceIndex = buildSurfaceIndex(lexicon, aliases);
}

/** Invalidate after tests / hot reload of extra JSON. */
export function resetConceptLexicon(): void {
  _lexicon = null;
  _aliases = null;
  _surfaceIndex = null;
  _flatMarketplace = null;
}

export function getConceptLexicon(): ConceptLexicon {
  ensureLoaded();
  return _lexicon!;
}

export function getConceptAliases(): Record<string, string> {
  ensureLoaded();
  return _aliases!;
}

export function getConceptSurfaceIndex(): Map<string, string> {
  ensureLoaded();
  return _surfaceIndex!;
}

export function resolveConceptId(idOrAlias: string): string {
  ensureLoaded();
  return canonicalId(idOrAlias, _aliases!);
}

export function getConceptSurfaces(conceptId: string): ConceptSurfaces | null {
  ensureLoaded();
  const id = resolveConceptId(conceptId);
  return _lexicon![id] || null;
}

/** All surface strings for a concept (en+ckb+ar+latin + id). */
export function conceptAllForms(conceptId: string): string[] {
  const s = getConceptSurfaces(conceptId);
  if (!s) return [conceptId];
  return [...new Set([resolveConceptId(conceptId), ...flattenConceptSurfaces(s)])];
}

let _flatMarketplace: Record<string, string[]> | null = null;

/**
 * Legacy flat map: concept → string[] (all languages mixed).
 * Kept for productI18n / liteSearchAi imports of MARKETPLACE_LEXICON.
 */
export function buildFlatMarketplaceLexicon(): Record<string, string[]> {
  ensureLoaded();
  if (_flatMarketplace) return _flatMarketplace;
  const out: Record<string, string[]> = {};
  for (const id of Object.keys(_lexicon!)) {
    out[id] = conceptAllForms(id).filter((f) => f !== id);
  }
  // Expose alias ids with same forms (shoes → footwear forms)
  for (const [from, to] of Object.entries(_aliases!)) {
    const canon = resolveConceptId(to);
    out[from] = out[canon] ? [...out[canon]] : conceptAllForms(canon).filter((f) => f !== canon);
  }
  _flatMarketplace = out;
  return out;
}

/**
 * Legacy Latin-only map for docs / gradual migration.
 */
export function buildFlatLatinAliases(): Record<string, string[]> {
  ensureLoaded();
  const out: Record<string, string[]> = {};
  for (const [id, surfaces] of Object.entries(_lexicon!)) {
    out[id] = [...surfaces.latin];
  }
  for (const [from, to] of Object.entries(_aliases!)) {
    const canon = resolveConceptId(to);
    out[from] = out[canon] ? [...out[canon]] : [];
  }
  return out;
}

/** Lookup normalized surface → concept (exact HashMap). */
export function lookupConceptBySurface(surface: string): string | null {
  const idx = getConceptSurfaceIndex();
  const key = normalizeLexiconSurface(surface);
  if (!key) return null;
  return idx.get(key) || null;
}
