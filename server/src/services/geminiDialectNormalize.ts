/**
 * Gemini-only dialect / language helpers for Lani.
 * Free Google Translate (gtx) must not be used for language jobs.
 */
import { geminiConfigured, geminiGenerateJson } from './geminiClient.js';
import {
  dialectTaxonomyPrompt,
  expandDialectSearchAliases,
  resolveUiLocale,
  type UiLocale
} from './kurdishDialects.js';

export type DialectNormalizeResult = {
  family: string | null;
  subDialect: string | null;
  uiLocale: UiLocale;
  searchTokens: string[];
  rewrittenQuery: string;
  notes?: string;
};

/**
 * Normalize any Kurdish dialect / Arabic / English shopper text into
 * search tokens + rewritten query for classical ranking.
 */
export async function geminiNormalizeDialectQuery(
  q: string,
  preferredLocale?: string
): Promise<DialectNormalizeResult | null> {
  const needle = String(q || '').trim().slice(0, 240);
  if (needle.length < 2) return null;

  const localAliases = expandDialectSearchAliases(needle);
  const ui = resolveUiLocale(preferredLocale);

  if (!geminiConfigured()) {
    return {
      family: null,
      subDialect: null,
      uiLocale: ui,
      searchTokens: localAliases.length ? localAliases : needle.split(/\s+/).filter(Boolean),
      rewrittenQuery: needle
    };
  }

  try {
    const loc = await geminiGenerateJson<{
      family?: string;
      subDialect?: string;
      uiLocale?: string;
      searchTokens?: string[];
      rewrittenQuery?: string;
      notes?: string;
    }>({
      system: [
        'You normalize Kurdish dialect shopper queries for an Iraq marketplace catalog search.',
        dialectTaxonomyPrompt(),
        'Return JSON: family, subDialect, uiLocale (ckb|kmr|bad|hac|ar|en), searchTokens (string[] of EN/CKB/AR/KMR retail keywords), rewrittenQuery (short catalog query), notes.',
        'Prefer concrete product nouns (phone, sofa, lamp). Keep IQD/prices as numbers when present.',
        'Never invent SKUs.'
      ].join('\n'),
      prompt: `Preferred UI locale hint: ${ui}\nUser query: ${needle}`,
      temperature: 0.1,
      maxTokens: 350,
      timeoutMs: 12000,
      skipQueue: true,
      primaryOnly: true
    });

    const tokens = [
      ...localAliases,
      ...((loc.searchTokens || []).map((t) => String(t || '').trim()).filter(Boolean))
    ];
    const uniq = [...new Set(tokens.map((t) => t.toLowerCase()))].slice(0, 28);
    return {
      family: loc.family ? String(loc.family) : null,
      subDialect: loc.subDialect ? String(loc.subDialect) : null,
      uiLocale: resolveUiLocale(loc.uiLocale || ui),
      searchTokens: uniq.length ? uniq : [needle],
      rewrittenQuery: String(loc.rewrittenQuery || needle).trim().slice(0, 160) || needle,
      notes: loc.notes ? String(loc.notes).slice(0, 200) : undefined
    };
  } catch (err: any) {
    console.warn('[dialect-normalize] soft-fail', err?.message || err);
    return {
      family: null,
      subDialect: null,
      uiLocale: ui,
      searchTokens: localAliases.length ? localAliases : [needle],
      rewrittenQuery: needle
    };
  }
}
