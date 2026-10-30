/**
 * Deterministic Kurdish Unicode normalizer (Sorani + Badini Arabic script).
 * Enforces Kurdish Academy / AsoSoft letter forms — never Arabic/Persian lookalikes.
 */

/** Strip forbidden Arabic/Persian letters and normalize punctuation. */
export function normalizeKurdishText(raw: string): string {
  let t = String(raw ?? '');
  if (!t) return t;

  // Forbidden Arabic/Persian → Kurdish forms
  t = t.replace(/\u0643/g, '\u06A9'); // ك → ک
  t = t.replace(/\u064A/g, '\u06CC'); // ي → ی
  t = t.replace(/\u0649/g, '\u06CC'); // ى → ی
  t = t.replace(/\u0629/g, '\u06D5'); // ة → ە
  t = t.replace(/\u0624/g, '\u06C6'); // ؤ → ۆ
  t = t.replace(/\u0623/g, '\u0626\u0627'); // أ → ئا
  t = t.replace(/\u0625/g, '\u0626\u06CC'); // إ → ئی

  // Word-final ه (+ optional ZWNJ) used as vowel → ە
  t = t.replace(/\u0647\u200c?(?=$|[^\u0600-\u06FF])/g, '\u06D5');
  t = t.replace(/\u0647\u200c?$/g, '\u06D5');

  // Never ZWNJ immediately after vowel ە
  t = t.replace(/\u06D5\u200c+/g, '\u06D5');

  // Normalize punctuation to Kurdish/Arabic forms when mixed Latin slips in
  t = t.replace(/,/g, '\u060C'); // ،
  t = t.replace(/;/g, '\u061B'); // ؛
  t = t.replace(/\?/g, '\u061F'); // ؟

  return t;
}

export type KurdishDialect = 'ckb' | 'badini';

/** Map app locale / Accept-Language tags to dialect. */
export function resolveKurdishDialect(localeOrDialect?: string | null): KurdishDialect {
  const raw = String(localeOrDialect || '')
    .trim()
    .toLowerCase()
    .replace(/_/g, '-');
  if (
    raw === 'bad' ||
    raw === 'hac' ||
    raw === 'badini' ||
    raw === 'ku-badini' ||
    raw === 'kmr-arab' ||
    raw.startsWith('kmr-arab')
  ) {
    return 'badini';
  }
  return 'ckb';
}
