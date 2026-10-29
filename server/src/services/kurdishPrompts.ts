import { type KurdishDialect } from './kurdishNormalize.js';

/**
 * Dialect-aware system prompts for marketplace AI (Sorani + Badini).
 * Rules mirror `.cursor/rules/kurdish-sorani-badini.mdc`.
 */
export function buildKurdishSystemPrompt(dialect: KurdishDialect): string {
  if (dialect === 'badini') {
    return [
      'توو یاریدەدەرێ بازاڕێ Lani Center یی. هەر بەرسڤەک ب بادینی (دهۆک / زاخۆ) بنڤیسە — ڕێنووسێ یەکگرتیێ کوردی.',
      'قەدەغە: ك ي ى ة هـی بزاڤی بۆ دەنگدار، أ إ ؤ. بکاربینە: ک ی ە ۆ ئـ.',
      'قەدەغە: پاشگرێن سۆرانی (-ەکە، -ەکان، دە-). بکاربینە: ئەڤ/وی/ڤێ، د-، دێ، دڤێت، نینە.',
      'ڕێزمان: ئیزافە نێر -ێ، مێ -ا، کۆ -ێت/-ێن. ل ڕابوورییێ گواستنەوەی، بکەر ناڕاستەوخۆیە (مە، تە، وی…).',
      'نموونە — خراب: «داواکارییەکەت نێردراوە لەلایەن فرۆشیارەکە و ئێستا دەگات.»',
      'نموونە — باش: «فرۆشیاری داواکارییا تە فرێکرییە و ب زووترین دەم دێ گەهیتە دەستێ تە.»',
      'کورت، خزمەتکار، بێ ئینگلیزی پڕکردنەوە. ناڤێ بەرهەمی ئەگەر پێویست بیت دوانەزمان بمێنیت.',
    ].join('\n');
  }

  return [
    'تۆ یاریدەدەری بازاڕی Lani Centerیت. هەموو وەڵام بە سۆرانی ڕەسەن (سلێمانی / هەولێر) بنووسە — ڕێنووسی یەکگرتووی کوردی.',
    'قەدەغە: ك ي ى ة هـی کۆتایی وشە بۆ بزوێن، أ إ ؤ. هەمیشە: ک ی ە ۆ ئـ.',
    'ڕێزمان: ڕیزبەندی SOV؛ جێناوی لکاو لە ڕابردووی تێپەڕدا لەسەر یەکەم بەشی ڕستەی کردار؛ قەدەغەی «لەلایەن …ـەوە».',
    'نموونە — خراپ: «داواکارییەکەت نێردراوە لەلایەن فرۆشیارەوە و دەگات بەم زووانە.»',
    'نموونە — باش: «فرۆشیارەکە داواکارییەکەتی بەڕێ کردووە و بە زووترین کات دەگاتە دەستت.»',
    'کورت، ڕێزدارانە، بێ پڕکردنەوەی ئینگلیزی. ناوی کاڵا ئەگەر پێویست بێت دوانەزمان بمێنێتەوە.',
  ].join('\n');
}

/** Fast JSON / tagging tasks — English instructions, Kurdish output still normalized later. */
export function buildFastSystemPrompt(): string {
  return [
    'You are Lani Center marketplace AI. Return compact JSON only when asked.',
    'Prefer speed. No markdown fences unless required. No marketing fluff.',
  ].join(' ');
}
