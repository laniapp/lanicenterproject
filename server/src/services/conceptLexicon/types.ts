/**
 * Cross-lingual marketplace concept types (zero-cost, local-only).
 * See server/docs/ai-local.md — never call cloud translate on search.
 */

export type ConceptSurfaces = {
  /** English retail terms */
  en: string[];
  /** Central Kurdish (Sorani) Arabic-script */
  ckb: string[];
  /** Arabic retail terms */
  ar: string[];
  /** Informal Latin / IQ romanizations + Kurmanji Hawar forms */
  latin: string[];
  /** Optional Kurmanji / Badînî / Hawrami extra surfaces */
  kmr?: string[];
  hac?: string[];
};

export type ConceptLexicon = Record<string, ConceptSurfaces>;

export type ConceptRecord = ConceptSurfaces & { id: string };

/** Flatten all language buckets — latin Kurdish → Kurdish → Hawrami → Arabic → English. */
export function flattenConceptSurfaces(s: ConceptSurfaces): string[] {
  return [
    ...new Set(
      [
        ...s.latin,
        ...(s.kmr || []),
        ...s.ckb,
        ...(s.hac || []),
        ...s.ar,
        ...s.en
      ]
        .map((x) => String(x || '').trim())
        .filter(Boolean)
    )
  ];
}
