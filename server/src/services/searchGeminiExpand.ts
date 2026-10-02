/**
 * Search query expand via free Pollinations OpenAI-compatible API.
 * Language read order: latin Kurdish → Kurdish (ckb) → Arabic → English.
 * Does not call Google AI Studio.
 */
import { geminiConfigured, geminiGenerateJson } from './geminiClient.js';

export type GeminiSearchExpand = {
  rewritten: string;
  keywords: string[];
  /** Romanized / Latin Kurdish */
  latin: string;
  ckb: string;
  ar: string;
  en: string;
};

const cache = new Map<string, { at: number; value: GeminiSearchExpand }>();
const TTL_MS = 10 * 60_000;
const MAX = 400;

function cacheGet(key: string): GeminiSearchExpand | null {
  const hit = cache.get(key);
  if (!hit) return null;
  if (Date.now() - hit.at > TTL_MS) {
    cache.delete(key);
    return null;
  }
  return hit.value;
}

function cacheSet(key: string, value: GeminiSearchExpand) {
  if (cache.size >= MAX) {
    const first = cache.keys().next().value;
    if (first) cache.delete(first);
  }
  cache.set(key, { at: Date.now(), value });
}

/** Expand a shopper query — latin → ckb → ar → en. */
export async function geminiExpandSearchQuery(
  q: string
): Promise<GeminiSearchExpand | null> {
  if (!geminiConfigured()) return null;
  // Cap length — free Yqcloud rejects long text (429 文字过长)
  const raw = String(q || '').trim().slice(0, 80);
  if (raw.length < 2) return null;

  const key = raw.toLowerCase();
  const cached = cacheGet(key);
  if (cached) return cached;

  try {
    const loc = await geminiGenerateJson<any>({
      temperature: 0,
      timeoutMs: 2200,
      maxTokens: 160,
      skipQueue: true,
      primaryOnly: true,
      system:
        'You expand retail search queries. Use natural latin Kurdish and Sorani Kurdish (ckb) in those fields. JSON only.',
      prompt: `Retail search "${raw}" read order latin-Kurdish→Kurdish→Arabic→English → {"rewritten":"","latin":"","ckb":"","ar":"","en":"","keywords":["",""]}`
    });

    const keywordsRaw = Array.isArray(loc?.keywords) ? loc.keywords : [];
    const keywords = keywordsRaw
      .map((x: unknown) => String(x || '').trim())
      .filter((t: string) => t.length >= 2);
    const value: GeminiSearchExpand = {
      rewritten: String(loc?.rewritten || raw).trim() || raw,
      latin: String(loc?.latin || '').trim(),
      ckb: String(loc?.ckb || '').trim(),
      ar: String(loc?.ar || '').trim(),
      en: String(loc?.en || '').trim(),
      keywords: [...new Set<string>(keywords)].slice(0, 10)
    };
    cacheSet(key, value);
    return value;
  } catch (err: any) {
    console.warn('[search:gemini] expand failed', err?.message || err);
    return null;
  }
}

/** Merge original query + expand in latin → ckb → ar → en order. */
export function mergeSearchExpand(q: string, exp: GeminiSearchExpand | null): string {
  if (!exp) return q;
  return [q, exp.rewritten, exp.latin, exp.ckb, exp.ar, exp.en, ...exp.keywords]
    .map((s) => String(s || '').trim())
    .filter(Boolean)
    .join(' ');
}
