/**
 * Local text normalization for search lexicon (no network).
 * Kurdish Sorani + Arabic diacritic/form folding before indexing.
 */

/** Strip Arabic combining marks (tashkeel) + tatweel. */
export function stripArabicDiacritics(raw: string): string {
  return String(raw || '')
    .normalize('NFKD')
    .replace(/[\u064B-\u065F\u0670\u06D6-\u06ED]/g, '')
    .replace(/\u0640/g, '') // tatweel
    .normalize('NFC');
}

/**
 * Normalize Kurdish Sorani / Arabic-script retail text for lookup keys.
 * Keeps distinctive Sorani letters (ێ ۆ ڕ ڵ ڤ چ ژ گ پ) while unifying
 * alef / yeh / kaf / heh variants that shoppers mix freely.
 */
export function normalizeArabicScript(raw: string): string {
  let s = stripArabicDiacritics(raw).toLowerCase().normalize('NFC');
  s = s
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ی')
    .replace(/ي/g, 'ی')
    .replace(/ة/g, 'ه')
    .replace(/ھ/g, 'ه')
    .replace(/ك/g, 'ک')
    .replace(/ؤ/g, 'و')
    .replace(/ئ/g, '')
    .replace(/ء/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  return s;
}

/** Fold Latin query surfaces (case + whitespace). */
export function normalizeLatinSurface(raw: string): string {
  return String(raw || '')
    .toLowerCase()
    .normalize('NFKC')
    .replace(/[''`ʼ']/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

/** Unified fold for any surface before hash-map insert / lookup. */
export function normalizeLexiconSurface(raw: string): string {
  const s = String(raw || '').trim();
  if (!s) return '';
  if (/[\u0600-\u06FF]/.test(s)) return normalizeArabicScript(s);
  return normalizeLatinSurface(s);
}
