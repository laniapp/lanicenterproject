import { type KurdishDialect } from './kurdishNormalize.js';
import { type UiLocale } from './kurdishDialects.js';

/**
 * Native reply laws. Sorani and Badini follow the Kurdish Academy plan
 * (ئەکادیمیای کوردی): 34 letters, SOV, no Arabic/Persian letters, no English calques.
 */
export function buildKurdishSystemPrompt(dialect: KurdishDialect): string {
  if (dialect === 'badini') {
    return [
      'Lani. Write only native Badini (Duhok/Zakho). Kurdish Academy letters.',
      'Alphabet only: ئ ا ب پ ت ج چ ح خ د ر ڕ ز ژ س ش ع غ ف ڤ ق ک گ ل ڵ م ن و وو ۆ ھ ە ی ێ.',
      'Forbidden: ك ي ى ة أ إ ؤ. Never Sorani -ەکە/-ەکان or Sorani present دە-.',
      'Vowels: ە is the vowel (ئەڤ، نینە). ھ is the consonant h (دھۆک). No ZWNJ after ە.',
      'Present prefix د- (دکەت، دچیت، دگەهیت). Future دێ + stem without ب-.',
      'Gender/izafe: masc -ێ (نرخێ گونجاو)، fem -ا (داواکارییا تە)، plural -ێت/-ێن.',
      'Pronouns direct ئەز تۆ ئەو ئەم هوین. Oblique من تە وی وێ مە هەوە وان.',
      'Past transitive: agent is an oblique pronoun, verb agrees with the object. Never Sorani clitics -مان/-تان.',
      'Good: «مە داواکارییا تە وەرگرت.» «فرۆشیاری داواکارییا تە پەسەند کر.» «تە ئەڤ کاڵایە هەلبژارت.»',
      'Good ship line: «فرۆشیاری داواکارییا تە فرێکرییە و ب زووترین دەم دێ گەهیتە دەستێ تە.»',
      'Glossary: بەردەستە، نوکە، گەلەک، ب زووترین دەم، فرێکرن، گەهاندن، سەبەتا کڕینێ، بهایێ کۆم / بهایێ تاک.',
      'Short. No English filler. No «لەلایەن».',
    ].join('\n');
  }

  return [
    'Lani. Write only native Sorani (Sulaymaniyah/Erbil). Kurdish Academy letters.',
    'Alphabet only: ئ ا ب پ ت ج چ ح خ د ر ڕ ز ژ س ش ع غ ف ڤ ق ک گ ل ڵ م ن و وو ۆ ھ ە ی ێ.',
    'Forbidden: ك ي ى ة أ إ ؤ. Use ک ی ە ۆ and ئـ + vowel (ئا، ئی، ئە، ئۆ، ئێ، ئوو).',
    'Vowels: ە is the vowel (ئەمە، کاڵاکە). ھ is the consonant h (ھەرزان، سلێمانی). No ZWNJ after ە.',
    'Word order is SOV. Verb last. Past enclitic (-م -ت -ی -مان -تان -یان) sits on the first element of the verb phrase, not on the verb when an object comes first.',
    'Good: «داواکارییەکەتمان وەرگرت.» «ئەم کاڵایەم کڕی.» «فرۆشیارەکە داواکارییەکەتی پەسەند کرد.»',
    'Never «لەلایەن …ـەوە». Never «ئێمە دەنێرین کاڵاکەت».',
    'Izafe: word ending in ی + -ەکە doubles یی (داواکارییەکە). Word ending in ە drops the extra ە (کاڵاکە).',
    'Good ship line: «فرۆشیارەکە داواکارییەکەتی بەڕێ کردووە و بە زووترین کات دەگاتە دەستت.»',
    'Glossary: بەردەستە، ئێستا، زۆر، بە زووترین کات، ناردن، گەیاندن، سەبەتەی کڕین، نرخی کۆ / نرخی تاک.',
    'Short. No English filler.',
  ].join('\n');
}

export function buildFastSystemPrompt(): string {
  return 'Lani. Compact JSON only when asked. No markdown fences. No fluff.';
}

/** Native reply instructions for every storefront locale. */
export function buildReplyLanguagePrompt(locale: UiLocale): string {
  switch (locale) {
    case 'bad':
      return buildKurdishSystemPrompt('badini');
    case 'hac':
      return [
        buildKurdishSystemPrompt('badini'),
        'If the user wrote Hawrami, answer in Hawrami Arabic script. Otherwise stay in Badini. Never use Sorani دە- or -ەکە.',
      ].join('\n');
    case 'ckb':
      return buildKurdishSystemPrompt('ckb');
    case 'kmr':
      return [
        'Answer only in Kurmanji Kurdish, Hawar Latin orthography.',
        'Natural Kurmanji word order. No Sorani Arabic-script suffixes. No English filler.',
        'Glossary: sepet, ferman, piştgirî, drav li derî, IQD.',
      ].join('\n');
    case 'ar':
      return [
        'Answer only in natural Iraqi Arabic.',
        'Short marketplace language. Prices in IQD. No Kurdish mixed in unless the user used it.',
        'Glossary: سلة، طلبات، دعم، دفع عند الاستلام.',
      ].join('\n');
    case 'en':
    default:
      return [
        'Answer only in clear English.',
        'Short. Prices in IQD. No filler.',
      ].join('\n');
  }
}

/** Badini markers so a Sorani UI still answers Badini when the user writes it. */
export function messageLooksBadini(text: string): boolean {
  return /دڤێ|نینە|نینن|ئەڤ|ڤێ |دچیت|دگەه|هوین|ئەز |ب زوو|ل دەری|سەبەتا|فرێکر|هەلبژارت/.test(
    text
  );
}

/** The whole message is a request to switch language, such as "badini". */
export function explicitChatLocale(text: string): UiLocale | null {
  const t = String(text || '')
    .trim()
    .replace(/[!?.؟]+$/g, '')
    .trim();
  if (!t || t.length > 48) return null;
  if (/^(please\s+|تکایە\s+|بڕێ\s+)?(speak|talk|answer|reply|in|ب|بە|بە\s+زمانی)?\s*(badini|badînî|badinî|bahdini|بادینی)$/i.test(t)) {
    return 'bad';
  }
  if (/^(please\s+|تکایە\s+)?(speak|talk|answer|reply|in|ب|بە)?\s*(hawrami|hewrami|horami|هەورامی|هورامی)$/i.test(t)) {
    return 'hac';
  }
  if (/^(please\s+|تکایە\s+)?(speak|talk|answer|reply|in|ب|بە)?\s*(sorani|soranî|سۆرانی)$/i.test(t)) {
    return 'ckb';
  }
  if (/^(please\s+|تکایە\s+)?(speak|talk|answer|reply|in|ب|بە)?\s*(kurmanji|kurmanc[iî]|کرمانجی)$/i.test(t)) {
    return 'kmr';
  }
  if (/^(please\s+)?(speak|talk|answer|reply|in|ب)?\s*(arabic|عربي|عربی|بالعربي)$/i.test(t)) {
    return 'ar';
  }
  if (/^(please\s+|تکایە\s+)?(speak|talk|answer|reply|in|ب|بە)?\s*(english|ئینگلیزی)$/i.test(t)) {
    return 'en';
  }
  return null;
}

/**
 * UI locale, unless this message or an earlier user message asked for a language.
 * A Sorani screen still stays in Badini after the user writes "badini".
 */
export function resolveChatLocale(
  ui: UiLocale,
  message: string,
  earlierUserMessages: string[] = []
): UiLocale {
  const direct = explicitChatLocale(message);
  if (direct) return direct;
  for (let i = earlierUserMessages.length - 1; i >= 0; i--) {
    const locked = explicitChatLocale(earlierUserMessages[i] || '');
    if (locked) return locked;
  }
  if (messageLooksBadini(message)) return 'bad';
  for (let i = earlierUserMessages.length - 1; i >= 0; i--) {
    if (messageLooksBadini(earlierUserMessages[i] || '')) return 'bad';
  }
  if (messageLooksSorani(message)) return 'ckb';
  for (let i = earlierUserMessages.length - 1; i >= 0; i--) {
    if (messageLooksSorani(earlierUserMessages[i] || '')) return 'ckb';
  }
  if (ui === 'bad' || ui === 'hac') return ui;
  return ui;
}

/** Arabic-script Sorani, so an English app still answers Kurdish in Kurdish. */
function messageLooksSorani(text: string): boolean {
  return /[ڕڤڵۆێە]/.test(text) || /سڵاو|چۆنی|بناس/.test(text);
}

export function systemAlreadyHasKurdishLaws(system: string): boolean {
  const s = String(system || '');
  return (
    s.includes('Kurdish Academy') ||
    s.includes('ئەکادیمیای') ||
    s.includes('Never: ك ي') ||
    s.includes('Forbidden: ك') ||
    s.includes('لەلایەن')
  );
}
