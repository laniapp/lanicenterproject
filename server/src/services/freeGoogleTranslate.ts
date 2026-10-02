/**
 * Free Google Translate (unofficial gtx client) — no API key.
 * Used for en / Central Kurdish (ckb) / Arabic catalog + search expansion.
 * Falls back gracefully on network/rate errors.
 */
import { allowFreeGoogleTranslate } from './aiMode.js';

export type TranslateLang = 'en' | 'ckb' | 'ar' | 'auto';

const CACHE_MAX = 2000;
const CACHE_TTL_MS = 6 * 60 * 60_000;
const cache = new Map<string, { at: number; text: string }>();

let lastCallAt = 0;
const MIN_GAP_MS = 80;

function sleep(ms: number) {
  return new Promise((r) => setTimeout(r, ms));
}

function cacheKey(text: string, to: string, from: string) {
  return `${from}|${to}|${text}`;
}

function googleTl(lang: TranslateLang): string {
  if (lang === 'ckb') return 'ckb'; // Central Kurdish (Sorani)
  if (lang === 'ar') return 'ar';
  if (lang === 'en') return 'en';
  return 'auto';
}

/** Parse gtx nested JSON response into translated string. */
function parseGtxPayload(json: unknown): string {
  if (!Array.isArray(json) || !Array.isArray(json[0])) return '';
  const chunks = json[0] as unknown[];
  const parts: string[] = [];
  for (const row of chunks) {
    if (Array.isArray(row) && typeof row[0] === 'string') parts.push(row[0]);
  }
  return parts.join('').trim();
}

/**
 * Translate via translate.googleapis.com client=gtx (free, no key).
 */
export async function freeGoogleTranslate(
  text: string,
  to: TranslateLang,
  from: TranslateLang = 'auto'
): Promise<string | null> {
  if (!allowFreeGoogleTranslate()) return null;
  const src = String(text || '').trim();
  if (!src) return '';
  if (to !== 'auto' && from === to) return src;
  // Skip tiny tokens / pure numbers / SKUs
  if (/^[\d\s.+_-]+$/.test(src) || src.length < 2) return src;

  const key = cacheKey(src.slice(0, 500), to, from);
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return hit.text;

  const wait = MIN_GAP_MS - (Date.now() - lastCallAt);
  if (wait > 0) await sleep(wait);
  lastCallAt = Date.now();

  const url =
    'https://translate.googleapis.com/translate_a/single' +
    `?client=gtx&sl=${encodeURIComponent(googleTl(from))}` +
    `&tl=${encodeURIComponent(googleTl(to))}` +
    `&dt=t&q=${encodeURIComponent(src.slice(0, 4500))}`;

  try {
    const res = await fetch(url, {
      method: 'GET',
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; LaniCenter/1.0)',
        Accept: '*/*'
      },
      signal: AbortSignal.timeout(8000)
    });
    if (!res.ok) {
      console.warn('[free-gt] HTTP', res.status);
      return null;
    }
    const json = await res.json();
    const out = parseGtxPayload(json);
    if (!out) return null;

    if (cache.size >= CACHE_MAX) {
      const first = cache.keys().next().value;
      if (first) cache.delete(first);
    }
    cache.set(key, { at: Date.now(), text: out });
    return out;
  } catch (err) {
    console.warn('[free-gt] failed', (err as Error)?.message || err);
    return null;
  }
}

/** Translate into en + ckb + ar. Prefer Gemini; gtx only if FREE_GOOGLE_TRANSLATE=1. */
export async function translateTrilingual(
  text: string,
  from: TranslateLang = 'auto'
): Promise<{ en: string; ckb: string; ar: string }> {
  const src = String(text || '').trim();
  if (!src) return { en: '', ckb: '', ar: '' };

  try {
    const { allowGeminiTranslate } = await import('./aiMode.js');
    const { geminiGenerateJson } = await import('./geminiClient.js');
    if (allowGeminiTranslate()) {
      const loc = await geminiGenerateJson<{
        en?: string;
        ckb?: string;
        ar?: string;
        kmr?: string;
      }>({
        system:
          'Translate marketplace retail text for Iraq. Return JSON en, ckb (Sorani Arabic script), ar, optional kmr (Kurmanji Hawar Latin). Keep brand/SKU unchanged.',
        prompt: `Source hint: ${from}\nText: ${src.slice(0, 500)}`,
        temperature: 0.1,
        maxTokens: 400,
        timeoutMs: 15000,
        skipQueue: true
      });
      return {
        en: String(loc.en || src).trim() || src,
        ckb: String(loc.ckb || src).trim() || src,
        ar: String(loc.ar || src).trim() || src
      };
    }
  } catch (err) {
    console.warn('[translateTrilingual] gemini fail', (err as Error)?.message || err);
  }

  const { allowFreeGoogleTranslate } = await import('./aiMode.js');
  if (!allowFreeGoogleTranslate()) {
    return { en: src, ckb: src, ar: src };
  }

  const [en, ckb, ar] = await Promise.all([
    freeGoogleTranslate(src, 'en', from),
    freeGoogleTranslate(src, 'ckb', from),
    freeGoogleTranslate(src, 'ar', from)
  ]);

  return {
    en: (en || src).trim(),
    ckb: (ckb || src).trim(),
    ar: (ar || src).trim()
  };
}

/** Detect script-ish source for smarter from= hints. */
export function guessSourceLang(text: string): TranslateLang {
  const t = String(text || '');
  if (/[\u0600-\u06FF]/.test(t)) {
    // Arabic script — could be ar or ckb; auto is safest
    return 'auto';
  }
  if (/[A-Za-z]/.test(t)) return 'en';
  return 'auto';
}
