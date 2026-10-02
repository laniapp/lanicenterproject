/**
 * Marketplace lexicon — thin façade over concept-centric registry.
 * Prefer importing from `./conceptLexicon/index.js` for new code.
 */
import {
  buildFlatMarketplaceLexicon,
  conceptAllForms,
  getConceptSurfaceIndex,
  lookupConceptBySurface,
  normalizeLexiconSurface,
  resetConceptLexicon
} from './conceptLexicon/index.js';

/** concept → surface forms (en + ckb + ar + latin). Lazy from registry. */
export const MARKETPLACE_LEXICON: Record<string, string[]> = new Proxy(
  {} as Record<string, string[]>,
  {
    get(_t, prop: string | symbol) {
      if (typeof prop !== 'string') return undefined;
      const flat = buildFlatMarketplaceLexicon();
      return flat[prop];
    },
    ownKeys() {
      return Reflect.ownKeys(buildFlatMarketplaceLexicon());
    },
    getOwnPropertyDescriptor(_t, prop) {
      const flat = buildFlatMarketplaceLexicon();
      if (typeof prop === 'string' && prop in flat) {
        return { configurable: true, enumerable: true, value: flat[prop] };
      }
      return undefined;
    },
    has(_t, prop) {
      return typeof prop === 'string' && prop in buildFlatMarketplaceLexicon();
    }
  }
);

/** Flatten for reverse lookup: surface → concept. */
export function lexiconSurfaceIndex(): Map<string, string> {
  return getConceptSurfaceIndex();
}

/** Expand a query token via local lexicon (all sibling forms). */
export function expandTokenLocal(token: string): string[] {
  const concept = lookupConceptBySurface(token);
  if (!concept) return [token];
  return conceptAllForms(concept);
}

/** Collect search aliases from source text using lexicon hits. */
export function lexiconAliasesFromText(text: string, limit = 16): string[] {
  const idx = getConceptSurfaceIndex();
  const tokens = normalizeLexiconSurface(text)
    .split(/\s+/)
    .filter((t) => t.length >= 2);
  const out = new Set<string>();
  for (const t of tokens) {
    const concept = idx.get(t);
    if (!concept) continue;
    for (const form of conceptAllForms(concept)) {
      out.add(form);
      if (out.size >= limit) return [...out];
    }
  }
  return [...out];
}

/** Test helper — reload builtin + extra JSON. */
export function resetMarketplaceLexicon(): void {
  resetConceptLexicon();
}
