export type { ConceptLexicon, ConceptSurfaces, ConceptRecord } from './types.js';
export { flattenConceptSurfaces } from './types.js';
export {
  normalizeArabicScript,
  normalizeLatinSurface,
  normalizeLexiconSurface,
  stripArabicDiacritics
} from './normalize.js';
export { BUILTIN_CONCEPT_LEXICON, CONCEPT_ID_ALIASES } from './builtin.js';
export {
  resetConceptLexicon,
  getConceptLexicon,
  getConceptAliases,
  getConceptSurfaceIndex,
  resolveConceptId,
  getConceptSurfaces,
  conceptAllForms,
  buildFlatMarketplaceLexicon,
  buildFlatLatinAliases,
  lookupConceptBySurface
} from './registry.js';
