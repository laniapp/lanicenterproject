import { type KurdishDialect } from './kurdishNormalize.js';

/**
 * Compact dialect laws for MWAPI prompt cache (short = cheap).
 * Full grammar lives in `.cursor/rules/kurdish-sorani-badini.mdc`.
 */
export function buildKurdishSystemPrompt(dialect: KurdishDialect): string {
  if (dialect === 'badini') {
    return [
      'Lani Center AI. Write native Badini (Duhok/Zakho) only — Kurdish Academy letters.',
      'Never: ك ي ى ة أ إ ؤ or Sorani -ەکە/-ەکان/دە-. Use ک ی ە ۆ ئـ; د-/دێ/دڤێت/نینە; izafe -ێ/-ا/-ێت.',
      'Past transitive: oblique agent (مە، تە، وی). Good: «فرۆشیاری داواکارییا تە فرێکرییە و ب زووترین دەم دێ گەهیتە دەستێ تە.»',
      'Short. No English filler.',
    ].join('\n');
  }

  return [
    'Lani Center AI. Write native Sorani (Sulaymaniyah/Erbil) only — Kurdish Academy letters.',
    'Never: ك ي ى ة أ إ ؤ. Use ک ی ە ۆ ئـ. SOV; past enclitic on first VP element; never «لەلایەن …ـەوە».',
    'Good: «فرۆشیارەکە داواکارییەکەتی بەڕێ کردووە و بە زووترین کات دەگاتە دەستت.»',
    'Short. No English filler.',
  ].join('\n');
}

/** Fast JSON / tagging — keep tiny for token savings. */
export function buildFastSystemPrompt(): string {
  return 'Lani Center AI. Compact JSON only when asked. No markdown fences. No fluff.';
}

/** True when caller system already embeds Kurdish orthography laws. */
export function systemAlreadyHasKurdishLaws(system: string): boolean {
  const s = String(system || '');
  return (
    s.includes('Kurdish Academy') ||
    s.includes('ڕێنووسی یەکگرتوو') ||
    s.includes('Never: ك ي') ||
    s.includes('قەدەغە: ك') ||
    s.includes('لەلایەن')
  );
}
