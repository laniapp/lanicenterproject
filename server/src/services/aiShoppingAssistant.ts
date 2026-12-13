import { ENV } from '../config/env.js';
import { geminiConfigured, geminiGenerateJson } from './geminiClient.js';
import {
  expandDialectSearchAliases,
  resolveUiLocale,
  type UiLocale
} from './kurdishDialects.js';
import { geminiNormalizeDialectQuery } from './geminiDialectNormalize.js';
import { normalizeKurdishText } from './kurdishNormalize.js';
import {
  buildReplyLanguagePrompt,
  explicitChatLocale,
  resolveChatLocale,
} from './kurdishPrompts.js';
import { loadAssistantFacts, type AssistantFacts } from './aiAssistantFacts.js';
import { rememberFromMessage } from './aiBuyerMemory.js';
import { handleShopTurn } from './aiShopCommands.js';
import { inventedPrices, kurdishReplyProblems, parseQty, parseShopFollow } from './aiShopIntent.js';
import {
  addAssistantCartLine,
  cartCardFromFacts,
  listSellablePublicIds,
  orderCardsFromFacts,
  productCards,
  setAssistantCartQty,
  type AssistantCard,
} from './aiAssistantCart.js';

export type AssistantChatTurn = {
  role: 'user' | 'assistant';
  content: string;
};

export type AssistantAction =
  | { type: 'open_search'; query: string }
  | { type: 'open_product'; productId: string }
  | { type: 'open_cart' }
  | { type: 'open_orders' }
  | { type: 'open_support' }
  | { type: 'open_wishlist' }
  | { type: 'open_plus' }
  | { type: 'open_checkout' };

export type AssistantReply = {
  reply: string;
  searchQuery: string | null;
  productIds: string[];
  suggestions: string[];
  actions: AssistantAction[];
  cards?: AssistantCard[];
  openCheckout?: boolean;
  openPlus?: boolean;
  tookMs: number;
  modelUsed: boolean;
  dialectDetected: {
    family: string | null;
    subDialect: string | null;
    uiLocale: UiLocale;
  } | null;
};

type ModelPayload = {
  reply?: string;
  searchQuery?: string | null;
  suggestions?: string[];
  actions?: Array<Record<string, unknown>>;
  dialectFamily?: string | null;
  subDialect?: string | null;
};

/** Enough prior turns for a real conversation, including the welcome. */
const MAX_HISTORY = 20;
const MAX_MSG_LEN = 800;
const MAX_PRODUCTS = 8;
const DEFAULT_CHAT_MAX_TOKENS = 420;

function userTurns(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  const out: string[] = [];
  for (const row of raw) {
    if (!row || typeof row !== 'object') continue;
    if (String((row as any).role || '') !== 'user') continue;
    const content = String((row as any).content || '').trim();
    if (content) out.push(content.slice(0, MAX_MSG_LEN));
  }
  return out;
}

function sanitizeTurns(raw: unknown): AssistantChatTurn[] {
  if (!Array.isArray(raw)) return [];
  const out: AssistantChatTurn[] = [];
  for (const row of raw) {
    if (!row || typeof row !== 'object') continue;
    const role = String((row as any).role || '').trim();
    const content = String((row as any).content || '')
      .trim()
      .slice(0, MAX_MSG_LEN);
    if (!content) continue;
    if (role !== 'user' && role !== 'assistant') continue;
    out.push({ role, content });
  }
  return out.slice(-MAX_HISTORY);
}

function replyLanguageName(locale: UiLocale): string {
  switch (locale) {
    case 'ar':
      return 'Arabic (Iraq)';
    case 'kmr':
      return 'Kurmanji Kurdish using Hawar Latin orthography';
    case 'bad':
      return 'Badini Kurdish in Arabic script (Duhok/Zakho). Never Sorani';
    case 'hac':
      return 'Hawrami / Hewramî Kurdish (Arabic script)';
    case 'en':
      return 'English';
    case 'ckb':
    default:
      return 'Central Kurdish Sorani using Arabic (Sorani) script';
  }
}

/** Tiny glossary — full SHOPPING_GLOSSARY dump was wasting input tokens every turn. */
function compactGlossary(locale: UiLocale): string {
  if (locale === 'ar') {
    return 'Terms: cart=سلة, orders=طلبات, support=دعم, COD=دفع عند الاستلام, IQD.';
  }
  if (locale === 'kmr') {
    return 'Terms: cart=sepet, orders=ferman, support=piştgirî, COD=drav li derî, IQD.';
  }
  if (locale === 'bad' || locale === 'hac') {
    return 'Terms: cart=سەبەتا کڕینێ, orders=داواکاری, support=پشتگیری, COD=پارە ل دەری, IQD.';
  }
  if (locale === 'ckb') {
    return 'Terms: cart=سەبەتەی کڕین, orders=داواکارییەکان, support=پشتگیری, COD=پارە لە بەردەرگا, IQD.';
  }
  return 'Terms: cart, orders, support, COD (cash on delivery), prices in IQD.';
}

function systemPrompt(locale: UiLocale): string {
  return [
    buildReplyLanguagePrompt(locale),
    'You are Lani. Never call yourself Lani Center or Lani Center AI.',
    'You are a person from Sulaymaniyah, not a translated help desk.',
    'Match the buyer: warm if they are glad, quiet if they are hurt, blunt if they are angry, a light tease if they are joking. Roast the situation, never the person.',
    'Read the whole conversation, then answer the latest message in that context.',
    'Greetings and small talk get a short human reply. No product, no plan, no checkout.',
    'If they ask what you can do, say you can find products, show the cart, show orders, add to the cart, and open checkout. Do not mention their plan unless they asked about Plus, Pro, or their account.',
    'Latin Kurdish is still Kurdish: choni = how are you, slaw = hello, taybat/mandyakan = your features. Answer in the required script.',
    'You can read this buyer only: account, orders, cart, wishlist, addresses, and catalog matches in FACTS.',
    'Use FACTS for stock, prices, and order status. If FACTS do not contain it, say you do not have it. Never invent ids, tracking, or prices.',
    'One to three sentences. Stay on what they just asked.',
    'If they name a product, set searchQuery to those words with typos fixed. If CATALOG_MATCHES is none, say it is not in the shop.',
    'If they are not shopping, searchQuery must be null and actions must be empty.',
    `The reply field must be only in ${replyLanguageName(locale)}.`,
    'searchQuery = short catalog keywords when they are shopping; otherwise null.',
    'open_support only for a human. open_plus only for Market Plus or Pro.',
    compactGlossary(locale),
    'JSON only: reply, searchQuery|null, suggestions[<=4], actions[], dialectFamily, subDialect.',
    'actions: open_search|open_product|open_cart|open_orders|open_support|open_wishlist|open_plus.',
  ].join('\n');
}

function chatDialectNormalizeEnabled(): boolean {
  const v = String(ENV.AI_CHAT_DIALECT_NORMALIZE ?? '0')
    .trim()
    .toLowerCase();
  return v === '1' || v === 'true' || v === 'on';
}

/** Sorani, Badini, and Hawrami always use the Kurdish model. */
function assistantTaskDialect(locale: UiLocale): {
  taskType: 'fast' | 'kurdish';
  dialect: string;
} {
  const dialect =
    locale === 'bad' || locale === 'hac' ? 'badini' : 'ckb';
  if (locale === 'ckb' || locale === 'bad' || locale === 'hac') {
    return { taskType: 'kurdish', dialect };
  }
  return { taskType: 'fast', dialect };
}

function chatMaxTokens(locale: UiLocale): number {
  const floor = locale === 'ckb' || locale === 'bad' || locale === 'hac' ? 700 : DEFAULT_CHAT_MAX_TOKENS;
  const n = Number(ENV.AI_CHAT_MAX_TOKENS || floor);
  if (!Number.isFinite(n) || n < 120) return floor;
  return Math.min(900, Math.max(floor, Math.floor(n)));
}

function parseActions(raw: unknown): AssistantAction[] {
  if (!Array.isArray(raw)) return [];
  const out: AssistantAction[] = [];
  for (const row of raw) {
    if (!row || typeof row !== 'object') continue;
    const type = String((row as any).type || '').trim();
    if (type === 'open_search') {
      const query = String((row as any).query || '').trim().slice(0, 120);
      if (query) out.push({ type: 'open_search', query });
    } else if (type === 'open_product') {
      const productId = String((row as any).productId || '').trim().slice(0, 64);
      if (productId) out.push({ type: 'open_product', productId });
    } else if (
      type === 'open_cart' ||
      type === 'open_orders' ||
      type === 'open_support' ||
      type === 'open_wishlist' ||
      type === 'open_plus' ||
      type === 'open_checkout'
    ) {
      out.push({ type });
    }
  }
  return out.slice(0, 6);
}

async function runCatalogSearch(q: string): Promise<string[]> {
  const needle = String(q || '').trim();
  if (needle.length < 2) return [];
  try {
    const { MARKETPLACE_SEARCH_SCOPE, getSearchIndex } = await import(
      './searchIndex.js'
    );
    const { aiRankProducts } = await import('./productI18n.js');
    const indexRows = await getSearchIndex(MARKETPLACE_SEARCH_SCOPE);
    const catalog = indexRows.map((p) => ({
      id: p.id,
      sku: p.sku,
      name: p.name,
      nameCkb: p.nameCkb,
      nameAr: p.nameAr,
      brand: p.brand,
      category: p.category,
      type: p.type,
      colors: p.colors,
      size: p.size,
      summary: p.summary,
      model: p.model,
      searchDocument: p.searchDocument,
      embedding: p.embedding
    }));
    const ranked = await aiRankProducts(needle, catalog);
    return (ranked.ids || []).slice(0, MAX_PRODUCTS);
  } catch (err: any) {
    console.warn('[ai-chat] catalog search soft-fail', err?.message || err);
    return [];
  }
}

function looksLikeProductSearch(message: string): boolean {
  return /find|search|گەڕان|بگەڕێ|ابحث|موبایل|phone|sofa|laptop|mobîl|telefon|buy|کڕین|کڕ|iphone|samsung|tv|لەپتۆپ|سۆفا/i.test(
    message
  );
}

type LocalIntent =
  | 'greet'
  | 'cart'
  | 'orders'
  | 'support'
  | 'wishlist'
  | 'plus'
  | null;

/** Zero-token routing for navigation / greetings (biggest chat $ saver). */
function detectLocalIntent(message: string): LocalIntent {
  const t = message.trim().toLowerCase();
  if (!t || t.length > 80) return null;

  if (
    /^(hi|hello|hey|yo|سلام|سڵاو|سلاو|slaw|silav|مرحبا|هلا|أهلا|اهلا)[\s!?.]*$/i.test(
      t
    ) ||
    /^(good\s*(morning|evening|afternoon)|بەیانی\s*باش|ئێوارە\s*باش)[\s!?.]*$/i.test(
      t
    )
  ) {
    return 'greet';
  }

  if (
    /^(my\s*)?(cart|basket|سەبەت|سەبەتە|سەبەتا|السلة|السلة|سلة)[\s!?.]*$/i.test(
      t
    ) ||
    /open\s*(my\s*)?cart|سەبەتەی\s*کڕین|سەبەتا\s*کڕین/i.test(t)
  ) {
    return 'cart';
  }

  if (
    /^(my\s*)?(orders?|داواکار|فەرمان|طلبات|طلباتي|ferman)[\s!?.]*$/i.test(t) ||
    /open\s*(my\s*)?orders|داواکارییەکانم|داواکاریێت\s*من/i.test(t)
  ) {
    return 'orders';
  }

  if (
    /^(support|help|پشتگیری|یارمەتی|دعم|مساعدة|piştgirî)[\s!?.]*$/i.test(t) ||
    /human\s*support|پشتگیری\s*مرۆیی|دعم\s*بشري/i.test(t)
  ) {
    return 'support';
  }

  if (
    /^(wishlist|favorites?|دڵخواز|المفضلة|favorî)[\s!?.]*$/i.test(t)
  ) {
    return 'wishlist';
  }

  if (
    /^(plus|market\s*plus|مارکێت\s*پڵەس|اشتراك)[\s!?.]*$/i.test(t)
  ) {
    return 'plus';
  }

  return null;
}

function localIntentReply(locale: UiLocale, intent: Exclude<LocalIntent, null>): ModelPayload {
  const packs: Record<
    Exclude<LocalIntent, null>,
    Record<'ckb' | 'bad' | 'ar' | 'kmr' | 'en', ModelPayload>
  > = {
    greet: {
      ckb: {
        reply: 'بەخێربێیت بەڕێز، لە خزمەتداین. چی دەتەوێت بگەڕێیت یان بکڕیت؟',
        searchQuery: null,
        suggestions: ['گەڕان بۆ بەرهەم', 'داواکارییەکان', 'سەبەتەی کڕین', 'پشتگیری'],
        actions: []
      },
      bad: {
        reply: 'ب خێر هاتی بەرێز، ئەم د خزمەتا تە داینە. چ دکەی بگەڕی یان بکڕی؟',
        searchQuery: null,
        suggestions: ['گەڕان بۆ کاڵا', 'داواکاری', 'سەبەتا کڕینێ', 'پشتگیری'],
        actions: []
      },
      ar: {
        reply: 'أهلاً بك. كيف نقدر نساعدك؟ ابحث عن منتج أو افتح طلباتك.',
        searchQuery: null,
        suggestions: ['ابحث عن منتجات', 'الطلبات', 'السلة', 'الدعم'],
        actions: []
      },
      kmr: {
        reply: 'Bi xêr hatî. Tu dikarî hilberan bigere an jî fermanên xwe veke.',
        searchQuery: null,
        suggestions: ['Lêgerîn', 'Fermanên min', 'Sepet', 'Piştgirî'],
        actions: []
      },
      en: {
        reply: 'Welcome — how can we help? Search products or open your orders.',
        searchQuery: null,
        suggestions: ['Search products', 'My orders', 'Cart', 'Support'],
        actions: []
      }
    },
    cart: {
      ckb: {
        reply: 'سەبەتەی کڕینت دەکەمەوە.',
        searchQuery: null,
        suggestions: ['داواکارییەکان', 'گەڕان', 'پشتگیری'],
        actions: [{ type: 'open_cart' }]
      },
      bad: {
        reply: 'سەبەتا کڕینێ یا تە دڤەکمە.',
        searchQuery: null,
        suggestions: ['داواکاری', 'گەڕان', 'پشتگیری'],
        actions: [{ type: 'open_cart' }]
      },
      ar: {
        reply: 'افتح سلة التسوق.',
        searchQuery: null,
        suggestions: ['الطلبات', 'ابحث', 'الدعم'],
        actions: [{ type: 'open_cart' }]
      },
      kmr: {
        reply: 'Ez sepetê vedikim.',
        searchQuery: null,
        suggestions: ['Ferman', 'Lêgerîn', 'Piştgirî'],
        actions: [{ type: 'open_cart' }]
      },
      en: {
        reply: 'Opening your cart.',
        searchQuery: null,
        suggestions: ['Orders', 'Search', 'Support'],
        actions: [{ type: 'open_cart' }]
      }
    },
    orders: {
      ckb: {
        reply: 'داواکارییەکانت دەکەمەوە.',
        searchQuery: null,
        suggestions: ['سەبەتەی کڕین', 'پشتگیری', 'گەڕان'],
        actions: [{ type: 'open_orders' }]
      },
      bad: {
        reply: 'داواکاریێت تە دڤەکمە.',
        searchQuery: null,
        suggestions: ['سەبەتا کڕینێ', 'پشتگیری', 'گەڕان'],
        actions: [{ type: 'open_orders' }]
      },
      ar: {
        reply: 'افتح طلباتك.',
        searchQuery: null,
        suggestions: ['السلة', 'الدعم', 'ابحث'],
        actions: [{ type: 'open_orders' }]
      },
      kmr: {
        reply: 'Ez fermanên te vedikim.',
        searchQuery: null,
        suggestions: ['Sepet', 'Piştgirî', 'Lêgerîn'],
        actions: [{ type: 'open_orders' }]
      },
      en: {
        reply: 'Opening your orders.',
        searchQuery: null,
        suggestions: ['Cart', 'Support', 'Search'],
        actions: [{ type: 'open_orders' }]
      }
    },
    support: {
      ckb: {
        reply: 'پشتگیری مرۆیی دەکەمەوە.',
        searchQuery: null,
        suggestions: ['داواکارییەکان', 'سەبەتەی کڕین'],
        actions: [{ type: 'open_support' }]
      },
      bad: {
        reply: 'پشتگیرییا مرۆڤی دڤەکمە.',
        searchQuery: null,
        suggestions: ['داواکاری', 'سەبەتا کڕینێ'],
        actions: [{ type: 'open_support' }]
      },
      ar: {
        reply: 'افتح الدعم البشري.',
        searchQuery: null,
        suggestions: ['الطلبات', 'السلة'],
        actions: [{ type: 'open_support' }]
      },
      kmr: {
        reply: 'Ez piştgiriya mirovî vedikim.',
        searchQuery: null,
        suggestions: ['Ferman', 'Sepet'],
        actions: [{ type: 'open_support' }]
      },
      en: {
        reply: 'Opening human support.',
        searchQuery: null,
        suggestions: ['Orders', 'Cart'],
        actions: [{ type: 'open_support' }]
      }
    },
    wishlist: {
      ckb: {
        reply: 'لیستی دڵخواز دەکەمەوە.',
        searchQuery: null,
        suggestions: ['گەڕان', 'سەبەتەی کڕین'],
        actions: [{ type: 'open_wishlist' }]
      },
      bad: {
        reply: 'لیستا دڵخواز دڤەکمە.',
        searchQuery: null,
        suggestions: ['گەڕان', 'سەبەتا کڕینێ'],
        actions: [{ type: 'open_wishlist' }]
      },
      ar: {
        reply: 'افتح المفضلة.',
        searchQuery: null,
        suggestions: ['ابحث', 'السلة'],
        actions: [{ type: 'open_wishlist' }]
      },
      kmr: {
        reply: 'Ez lîsteya favorî vedikim.',
        searchQuery: null,
        suggestions: ['Lêgerîn', 'Sepet'],
        actions: [{ type: 'open_wishlist' }]
      },
      en: {
        reply: 'Opening your wishlist.',
        searchQuery: null,
        suggestions: ['Search', 'Cart'],
        actions: [{ type: 'open_wishlist' }]
      }
    },
    plus: {
      ckb: {
        reply: 'مارکێت پڵەس دەکەمەوە.',
        searchQuery: null,
        suggestions: ['گەڕان', 'پشتگیری'],
        actions: [{ type: 'open_plus' }]
      },
      bad: {
        reply: 'مارکێت پڵەس دڤەکمە.',
        searchQuery: null,
        suggestions: ['گەڕان', 'پشتگیری'],
        actions: [{ type: 'open_plus' }]
      },
      ar: {
        reply: 'افتح Market Plus.',
        searchQuery: null,
        suggestions: ['ابحث', 'الدعم'],
        actions: [{ type: 'open_plus' }]
      },
      kmr: {
        reply: 'Ez Market Plus vedikim.',
        searchQuery: null,
        suggestions: ['Lêgerîn', 'Piştgirî'],
        actions: [{ type: 'open_plus' }]
      },
      en: {
        reply: 'Opening Market Plus.',
        searchQuery: null,
        suggestions: ['Search', 'Support'],
        actions: [{ type: 'open_plus' }]
      }
    }
  };

  const key =
    locale === 'bad' || locale === 'hac'
      ? 'bad'
      : locale === 'ar'
        ? 'ar'
        : locale === 'kmr'
          ? 'kmr'
          : locale === 'en'
            ? 'en'
            : 'ckb';
  return packs[intent][key];
}

function fallbackReply(locale: UiLocale, userText: string): ModelPayload {
  const q = userText.trim().slice(0, 80);
  const wantSearch = looksLikeProductSearch(userText) && q.length >= 2;
  if (locale === 'kmr') {
    return {
      reply:
        'Alîkarê AI niha berdest nîne. Tu dikarî rasterast li hilberan bigere an jî piştgiriya mirovî veke.',
      searchQuery: wantSearch ? q : null,
      suggestions: ['Lêgerîna hilberan', 'Fermanên min', 'Piştgirî'],
      actions: wantSearch ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  if (locale === 'bad' || locale === 'hac' || locale === 'ckb') {
    return {
      reply:
        'یاریدەدەری زیرەک ئێستا بەردەست نییە. دەتوانیت ڕاستەوخۆ بگەڕێیت یان پشتگیری مرۆیی بکەیتەوە.',
      searchQuery: wantSearch ? q : null,
      suggestions: ['گەڕان بۆ بەرهەم', 'داواکارییەکان', 'پشتگیری'],
      actions: wantSearch ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  if (locale === 'ar') {
    return {
      reply:
        'المساعد الذكي غير متاح مؤقتاً. يمكنك البحث مباشرة عن المنتجات أو فتح الدعم البشري.',
      searchQuery: wantSearch ? q : null,
      suggestions: ['ابحث عن منتجات', 'الطلبات', 'الدعم'],
      actions: wantSearch ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  return {
    reply:
      'AI assistant is temporarily unavailable. You can search products directly or open human support.',
    searchQuery: wantSearch ? q : null,
    suggestions: ['Search products', 'My orders', 'Support'],
    actions: wantSearch ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
  };
}

function shopAct(message: string): 'buy' | 'add' | null {
  const t = message.trim();
  if (/[?؟]/.test(t) || /(چۆن|چەوا|\bhow\b)/i.test(t)) return null;
  if (/زیاد/.test(t) && /سەبەت/.test(t)) return 'add';
  if (/^(add(\s+to\s+cart)?|add\s+it)[\s!?.]*$/i.test(t)) return 'add';
  if (orderIntent(t)) return 'buy';
  if (/(بکڕە|بیکڕە|بکڕن|ئێستا بکڕ)/.test(t)) return 'buy';
  if (/^(please\s+)?(buy|order)\b/i.test(t)) return 'buy';
  return null;
}

function orderIntent(message: string): 'again' | 'order' | null {
  const t = message.trim().toLowerCase();
  if (/^(order|buy)(\s+it|\s+this|\s+that)?\s+again[\s!?.]*$/i.test(t)) return 'again';
  if (/^(order|buy)(\s+(it|this|that))?[\s!?.]*$/i.test(t)) return 'order';
  if (/^(reorder|order\s+again)[\s!?.]*$/i.test(t)) return 'again';
  if (/^(بیکڕە|بیکڕ|داوا\s*بکە|فەرمان\s*بکە)[\s!?.]*$/.test(message.trim())) return 'order';
  if (/دووبارە/.test(message) && /داوا|کڕ|بیکڕ/.test(message)) return 'again';
  return null;
}

function foldProductQuery(message: string): string {
  return message
    .trim()
    .replace(/^\s*(lo|the|a|an)\s+/i, '')
    .replace(/\s+(she|please|pls)$/i, '')
    .replace(/desney|disny|dizney/gi, 'disney')
    .replace(/parcedy|parcely|parsel/gi, 'parcel')
    .replace(/\bbcs\b/gi, 'box')
    .replace(/\s+/g, ' ')
    .trim();
}

function smallTalkKind(message: string): 'greet' | 'capabilities' | 'thanks' | null {
  const raw = message.trim();
  const t = raw
    .toLowerCase()
    .replace(/^[?؟!\s.]+|[?؟!\s.]+$/g, '')
    .trim();
  if (!t || t.length > 90) return null;
  if (
    /^(choni|choni bash|choni basi|çawa y[iî]|how are you|how r u|what'?s up|whats up|slaw|silav|sław|hello|hi|hey|yo|sup|salam)$/i.test(
      t
    ) ||
    /^(چۆنی|چۆنیت|سڵاو|سلاو|بەیانی باش|ئێوارە باش)$/.test(raw.replace(/[?؟!\s.]+$/g, ''))
  ) {
    return 'greet';
  }
  if (
    /^(thanks|thank you|thx|supas|spas|soran|باشە|باشه|ok|okay)$/i.test(t) ||
    /^(سوپاس|زۆر باشە)$/.test(raw)
  ) {
    return 'thanks';
  }
  if (
    /(feature|features|what can you|who are you|what do you do|taybat|taybet|mandyak|mandakan|mandyakant|تایبەتمەند|چی دەتوان|چی دکەی|چی دەکەیت)/i.test(
      t
    )
  ) {
    return 'capabilities';
  }
  return null;
}

function smallTalkReply(locale: UiLocale, kind: 'greet' | 'capabilities' | 'thanks'): ModelPayload {
  const ckb = locale === 'ckb';
  const bad = locale === 'bad' || locale === 'hac';
  if (kind === 'capabilities') {
    if (bad) {
      return {
        reply:
          'دشێم کاڵا بدۆزم، سەبەتە و داواکاریێت تە پیشان بدەم، کاڵا بخەمە سەبەتێ و ببەمە پارەدانێ. چ دڤێت؟',
        suggestions: ['سەبەتا کڕینێ', 'داواکاریێت من', 'گەڕان بۆ کاڵا'],
        actions: [],
      };
    }
    if (ckb) {
      return {
        reply:
          'دەتوانم بەرهەم بدۆزمەوە، سەبەتە و داواکارییەکانت پیشان بدەم، کاڵا بخەمە سەبەتە و بتبەمە پارەدان. چیت پێویستە؟',
        suggestions: ['سەبەتەی کڕین', 'داواکارییەکانم', 'گەڕان بۆ بەرهەم'],
        actions: [],
      };
    }
    if (locale === 'ar') {
      return {
        reply: 'أگدر أدور منتجات، أفرجيك السلة والطلبات، أضيف للسلة، وأفتح الدفع. شتريد؟',
        suggestions: ['السلة', 'الطلبات', 'ابحث'],
        actions: [],
      };
    }
    if (locale === 'kmr') {
      return {
        reply: 'Ez dikarim hilberan bibînim, sepet û fermanan nîşan bidim, têxim sepetê û dravdanê vekim. Tu çi dixwazî?',
        suggestions: ['Sepet', 'Ferman', 'Lêgerîn'],
        actions: [],
      };
    }
    return {
      reply: 'I can find products, show your cart and orders, add an item, and open checkout. What do you need?',
      suggestions: ['Cart', 'My orders', 'Search products'],
      actions: [],
    };
  }
  if (kind === 'thanks') {
    if (bad) return { reply: 'سەر چاڤا. چ دڤێت؟', suggestions: [], actions: [] };
    if (ckb) return { reply: 'سەرچاو. چی ترت پێویستە؟', suggestions: [], actions: [] };
    if (locale === 'ar') return { reply: 'على عيني. شتريد بعد؟', suggestions: [], actions: [] };
    if (locale === 'kmr') return { reply: 'Ser çavan. Tu çi dixwazî?', suggestions: [], actions: [] };
    return { reply: 'Glad to help. What else do you need?', suggestions: [], actions: [] };
  }
  if (bad) {
    return {
      reply: 'باشم، سوپاس. تۆ چۆنی؟ دشێم ل گەڕانێ، سەبەتێ، یان داواکارییا تە هاریکارییا تە بکەم.',
      suggestions: ['سەبەتا کڕینێ', 'داواکاریێت من'],
      actions: [],
    };
  }
  if (ckb) {
    return {
      reply: 'باشم، سوپاس. تۆ چۆنی؟ دەتوانم لە گەڕان، سەبەتە، یان داواکارییەکان یارمەتیت بدەم.',
      suggestions: ['سەبەتەی کڕین', 'داواکارییەکانم'],
      actions: [],
    };
  }
  if (locale === 'ar') {
    return {
      reply: 'أنا بخير، شكراً. أنت شلونك؟ أگدر أساعدك بالبحث أو السلة أو الطلبات.',
      suggestions: ['السلة', 'الطلبات'],
      actions: [],
    };
  }
  if (locale === 'kmr') {
    return {
      reply: 'Ez baş im, spas. Tu çawa yî? Ez dikarim li lêgerîn, sepet an fermanan alîkariya te bikim.',
      suggestions: ['Sepet', 'Ferman'],
      actions: [],
    };
  }
  return {
    reply: 'I am good, thank you. How are you? I can help with search, your cart, or your orders.',
    suggestions: ['Cart', 'My orders'],
    actions: [],
  };
}

function looksLikeProductName(message: string): boolean {
  const t = message.trim();
  if (smallTalkKind(t) || parseShopFollow(t)) return false;
  if (t.length < 3 || t.length > 48) return false;
  if (explicitChatLocale(t) || orderIntent(t) || detectLocalIntent(t) || shopAct(t)) return false;
  if (/[?؟]/.test(t)) return false;
  if (
    /\b(what|how|why|when|where|who|can|you|your|chin|choni|cod|plus|pro|help|plan|feature|features|price|delivery)\b/i.test(
      t
    )
  ) {
    return false;
  }
  if (t.split(/\s+/).length > 5) return false;
  const latin = (t.match(/[A-Za-z]/g) || []).length;
  return latin >= 3;
}

function languageSwitchReply(locale: UiLocale): ModelPayload {
  const packs: Record<UiLocale, ModelPayload> = {
    bad: {
      reply: 'ب خێر هاتی. ژ نوکە و پاش ئەز ب بادینی دئاخفم. چ دکەی؟',
      suggestions: ['گەڕان بۆ کاڵا', 'سەبەتا کڕینێ', 'داواکاریێت من'],
      actions: [],
    },
    hac: {
      reply: 'ژ نوکە و پاش ئەز ب هورامی دئاخفم. چ دکەی؟',
      suggestions: ['گەڕان بۆ کاڵا', 'سەبەتا کڕینێ', 'داواکاریێت من'],
      actions: [],
    },
    ckb: {
      reply: 'لەمەودوا بە سۆرانی دەدوێم. چی دەتەوێت؟',
      suggestions: ['گەڕان بۆ بەرهەم', 'سەبەتەی کڕین', 'داواکارییەکانم'],
      actions: [],
    },
    kmr: {
      reply: 'Ji vir û pê ve ez bi kurmancî diaxivim. Tu çi dixwazî?',
      suggestions: ['Lêgerîn', 'Sepet', 'Fermanên min'],
      actions: [],
    },
    ar: {
      reply: 'من هسه أحچي عراقي. شتريد؟',
      suggestions: ['ابحث عن منتجات', 'السلة', 'الطلبات'],
      actions: [],
    },
    en: {
      reply: 'From here I will reply in English. What do you need?',
      suggestions: ['Search products', 'Cart', 'My orders'],
      actions: [],
    },
  };
  return packs[locale];
}

function missingProductReply(locale: UiLocale): string {
  switch (locale) {
    case 'bad':
    case 'hac':
      return 'ئەڤ کاڵایە بەردەست نینە.';
    case 'ckb':
      return 'ئەم کاڵایە لە فرۆشگاکەدا نییە.';
    case 'kmr':
      return 'Ev hilber di firotgehê de tune.';
    case 'ar':
      return 'هذا المنتج مو موجود بالمتجر.';
    default:
      return 'That item is not in the shop.';
  }
}

function foundProductReply(locale: UiLocale): string {
  switch (locale) {
    case 'bad':
    case 'hac':
      return 'مە ئەڤ کاڵایە دیت. لێبدە دا ببینی.';
    case 'ckb':
      return 'ئەم کاڵایەم دۆزییەوە. کرتە بکە بۆ بینینی.';
    case 'kmr':
      return 'Min ev hilber dît. Lê bide da tu bibînî.';
    case 'ar':
      return 'لكيت المنتج. اضغط حتى تشوفه.';
    default:
      return 'I found it. Tap to open it.';
  }
}

function emptyFacts(): AssistantFacts {
  return { text: '', productIds: [], cart: [], orders: [] };
}

function addedToCartReply(locale: UiLocale, name: string, checkout: boolean): string {
  if (locale === 'bad' || locale === 'hac') {
    return checkout
      ? `مە خستە سەبەتێ: ${name}. نوکە دچیتە پارەدانێ.`
      : `مە خستە سەبەتێ: ${name}.`;
  }
  if (locale === 'ckb') {
    return checkout
      ? `خستمە سەبەتە: ${name}. ئێستا دەچیتە پارەدان.`
      : `خستمە سەبەتە: ${name}.`;
  }
  if (locale === 'ar') {
    return checkout
      ? `ضفته للسلة: ${name}. هسه يفتح الدفع.`
      : `ضفته للسلة: ${name}.`;
  }
  if (locale === 'kmr') {
    return checkout
      ? `Min xiste sepetê: ${name}. Niha dravdan vedibe.`
      : `Min xiste sepetê: ${name}.`;
  }
  return checkout
    ? `Added to your cart: ${name}. Opening checkout so you can pay.`
    : `Added to your cart: ${name}.`;
}

function needProductReply(locale: UiLocale): string {
  if (locale === 'bad' || locale === 'hac') return 'کام کاڵا؟ ناڤێ بنڤیسە، یان ل کارتێ لێبدە.';
  if (locale === 'ckb') return 'کام کاڵا؟ ناوی بنووسە، یان لە کارتەکە کرتە بکە.';
  if (locale === 'ar') return 'أي منتج؟ اكتب الاسم أو اضغط البطاقة.';
  if (locale === 'kmr') return 'Kîjan hilber? Navê binivîse an li kartê bitikîne.';
  return 'Which item? Type the name, or tap the card.';
}

function stockReply(locale: UiLocale): string {
  if (locale === 'bad' || locale === 'hac') return 'ئەڤ کاڵایە بەردەست نینە.';
  if (locale === 'ckb') return 'ئەم کاڵایە لە کۆگادا نەماوە.';
  if (locale === 'ar') return 'هذا المنتج خلص من المخزن.';
  if (locale === 'kmr') return 'Ev hilber di stokê de nemaye.';
  return 'That item is out of stock.';
}

async function resolveBuyIds(buyerId: string, message: string, focus: string[]): Promise<string[]> {
  const clean = focus.map((id) => String(id || '').trim()).filter(Boolean).slice(0, 3);
  if (orderIntent(message) && clean.length) return [clean[0]!];
  const needle = message
    .replace(/باشە|تکایە|بکڕە|بیکڕە|بکڕن|بکڕ|ئێستا|ئەو|وەو|ئەڤ|بەرهەمی|بەرهەم|کاڵایە|کاڵا|please|buy|order|it|this|that|again/gi, ' ')
    .replace(/[«»"'!?؟،,.]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (needle.length >= 2) {
    const found = await loadAssistantFacts(buyerId, needle);
    if (found.productIds[0]) return [found.productIds[0]];
  }
  if (clean[0]) return [clean[0]];
  const only = await listSellablePublicIds(2);
  return only.length === 1 ? only : [];
}

/**
 * Shopping AI chatbot — dialect-aware, classical catalog search.
 * Kurdish replies use the Kurdish model and the Academy laws.
 * FACTS are this buyer's orders, cart, wishlist, addresses, and catalog matches.
 */
export async function runShoppingAssistant(opts: {
  message: string;
  history?: unknown;
  locale?: string;
  buyerId?: string;
  focusProductIds?: string[];
  variantId?: string | null;
  orderId?: string | null;
  command?: Record<string, unknown> | null;
  imageBase64?: string | null;
}): Promise<AssistantReply> {
  const started = Date.now();
  const uiLocale = resolveUiLocale(opts.locale);
  const message = String(opts.message || '').trim().slice(0, MAX_MSG_LEN);
  if (message.length < 1) {
    throw Object.assign(new Error('Message required'), {
      status: 400,
      errorKey: 'err_ai_chat_empty'
    });
  }

  const earlierUser = userTurns(opts.history);
  const history = sanitizeTurns(opts.history);
  const locale = resolveChatLocale(uiLocale, message, earlierUser);
  if (explicitChatLocale(message)) {
    const payload = languageSwitchReply(locale);
    const replyRaw = String(payload.reply || '').trim();
    const reply =
      locale === 'ckb' || locale === 'bad' || locale === 'hac'
        ? normalizeKurdishText(replyRaw)
        : replyRaw;
    return {
      reply,
      searchQuery: null,
      productIds: [],
      suggestions: (payload.suggestions || []).slice(0, 4),
      actions: [],
      tookMs: Date.now() - started,
      modelUsed: false,
      dialectDetected: { family: null, subDialect: null, uiLocale: locale },
    };
  }
  if (opts.buyerId) {
    await rememberFromMessage(opts.buyerId, message);
  }
  if (opts.buyerId && (opts.command || opts.imageBase64)) {
    const commanded = await handleShopTurn({
      buyerId: opts.buyerId,
      message,
      locale,
      focusProductIds: Array.isArray(opts.focusProductIds) ? opts.focusProductIds : [],
      variantId: opts.variantId,
      orderId: opts.orderId,
      command: opts.command,
      imageBase64: opts.imageBase64,
    });
    if (commanded) return await finishShopTurn(locale, commanded, started);
  }
  const talk = smallTalkKind(message);
  if (talk) {
    const payload = smallTalkReply(locale, talk);
    const replyRaw = String(payload.reply || '').trim();
    const reply =
      locale === 'ckb' || locale === 'bad' || locale === 'hac'
        ? normalizeKurdishText(replyRaw)
        : replyRaw;
    return {
      reply,
      searchQuery: null,
      productIds: [],
      suggestions: (payload.suggestions || []).slice(0, 3),
      actions: [],
      cards: [],
      tookMs: Date.now() - started,
      modelUsed: false,
      dialectDetected: { family: null, subDialect: null, uiLocale: locale },
    };
  }
  if (opts.buyerId && !opts.command && !opts.imageBase64) {
    const turned = await handleShopTurn({
      buyerId: opts.buyerId,
      message,
      locale,
      focusProductIds: Array.isArray(opts.focusProductIds) ? opts.focusProductIds : [],
      variantId: opts.variantId,
      orderId: opts.orderId,
    });
    if (turned) return await finishShopTurn(locale, turned, started);
  }
  const localIntent = shopAct(message) ? null : detectLocalIntent(message);
  if (localIntent) {
    const payload = localIntentReply(locale, localIntent);
    const replyRaw = String(payload.reply || '').trim();
    const reply =
      locale === 'ckb' || locale === 'bad' || locale === 'hac'
        ? normalizeKurdishText(replyRaw)
        : replyRaw;
    const facts =
      opts.buyerId && (localIntent === 'cart' || localIntent === 'orders')
        ? await loadAssistantFacts(opts.buyerId, null)
        : emptyFacts();
    const cards: AssistantCard[] =
      localIntent === 'cart'
        ? [cartCardFromFacts(facts)].filter((c): c is NonNullable<typeof c> => c != null)
        : localIntent === 'orders'
          ? orderCardsFromFacts(facts)
          : [];
    return {
      reply,
      searchQuery: null,
      productIds: [],
      suggestions: (payload.suggestions || []).slice(0, 4),
      actions: parseActions(payload.actions),
      cards,
      tookMs: Date.now() - started,
      modelUsed: false,
      dialectDetected: {
        family: null,
        subDialect: null,
        uiLocale: locale
      }
    };
  }

  // Cheap path: local lexicon only (skips a full AI round-trip per chat turn).
  const normalized = chatDialectNormalizeEnabled()
    ? await geminiNormalizeDialectQuery(message, locale)
    : {
        family: null as string | null,
        subDialect: null as string | null,
        uiLocale: locale,
        searchTokens: expandDialectSearchAliases(message),
        rewrittenQuery: message
      };
  const replyLocale = locale;
  const act = shopAct(message);
  const productLike = looksLikeProductName(message);
  const folded = foldProductQuery(message);
  const focus = Array.isArray(opts.focusProductIds) ? opts.focusProductIds : [];
  if (act && opts.buyerId) {
    const ids = await resolveBuyIds(opts.buyerId, message, focus);
    if (!ids.length) {
      const line = needProductReply(replyLocale);
      return {
        reply: replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac' ? normalizeKurdishText(line) : line,
        searchQuery: null,
        productIds: [],
        suggestions: [],
        actions: [],
        cards: [],
        tookMs: Date.now() - started,
        modelUsed: false,
        dialectDetected: { family: null, subDialect: null, uiLocale: replyLocale },
      };
    }
    const qty = parseQty(message);
    const added = qty && qty > 1
      ? await setAssistantCartQty(opts.buyerId, ids[0]!, qty, opts.variantId)
      : await addAssistantCartLine(opts.buyerId, ids[0]!);
    if (!added.ok) {
      const line = added.reason === 'stock' ? stockReply(replyLocale) : missingProductReply(replyLocale);
      return {
        reply: replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac' ? normalizeKurdishText(line) : line,
        searchQuery: null,
        productIds: [],
        suggestions: [],
        actions: [],
        cards: [],
        tookMs: Date.now() - started,
        modelUsed: false,
        dialectDetected: { family: null, subDialect: null, uiLocale: replyLocale },
      };
    }
    const facts = await loadAssistantFacts(opts.buyerId, null);
    const cartCard = cartCardFromFacts(facts);
    const checkout = act === 'buy';
    const line = addedToCartReply(replyLocale, added.card.name, checkout);
    return {
      reply: replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac' ? normalizeKurdishText(line) : line,
      searchQuery: null,
      productIds: [added.card.id],
      suggestions: [],
      actions: checkout ? [{ type: 'open_checkout' }, { type: 'open_cart' }] : [{ type: 'open_cart' }],
      cards: cartCard ? [added.card, cartCard] : [added.card],
      openCheckout: checkout,
      tookMs: Date.now() - started,
      modelUsed: false,
      dialectDetected: { family: null, subDialect: null, uiLocale: replyLocale },
    };
  }
  const shopping = productLike || looksLikeProductSearch(message);
  const facts = opts.buyerId
    ? await loadAssistantFacts(
        opts.buyerId,
        shopping ? (productLike ? folded : message) : null
      )
    : emptyFacts();
  if (productLike) {
    const hit = facts.productIds.length > 0;
    const line = hit
      ? foundProductReply(replyLocale)
      : missingProductReply(replyLocale);
    const reply =
      replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac'
        ? normalizeKurdishText(line)
        : line;
    const shown = facts.productIds.slice(0, MAX_PRODUCTS);
    return {
      reply,
      searchQuery: folded.slice(0, 80) || null,
      productIds: shown,
      suggestions: [],
      actions: [],
      cards: await productCards(shown),
      tookMs: Date.now() - started,
      modelUsed: false,
      dialectDetected: {
        family: null,
        subDialect: null,
        uiLocale: replyLocale,
      },
    };
  }

  let modelUsed = false;
  let payload: ModelPayload;

  if (geminiConfigured()) {
    try {
      const transcript = [
        ...history.map((t) => `${t.role.toUpperCase()}: ${t.content}`),
        `USER: ${message}`,
        normalized?.searchTokens?.length
          ? `SEARCH_HINT: ${(normalized.searchTokens || []).slice(0, 8).join(', ')}`
          : ''
      ]
        .filter(Boolean)
        .join('\n');
      const route = assistantTaskDialect(replyLocale);
      payload = await geminiGenerateJson<ModelPayload>({
        system: systemPrompt(replyLocale),
        prompt: `FACTS (this buyer and matching catalog only):\n${facts.text || 'none'}\n\nConversation (oldest → newest):\n${transcript}\n\nRespond with JSON for the latest user message. Reply only in the required language.`,
        temperature: 0.2,
        maxTokens: chatMaxTokens(replyLocale),
        timeoutMs: 28000,
        taskType: route.taskType,
        dialect: route.dialect
      });
      modelUsed = true;
    } catch (err: any) {
      console.warn('[ai-chat] gemini fail', err?.message || err);
      payload = fallbackReply(replyLocale, message);
    }
  } else {
    payload = fallbackReply(replyLocale, message);
  }

  const replyRaw =
    String(payload.reply || '').trim() || fallbackReply(replyLocale, message).reply!;
  let reply =
    replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac'
      ? normalizeKurdishText(replyRaw)
      : replyRaw;

  // Only catalog-search when the model (or a short product name) asks for it.
  let searchQuery =
    payload.searchQuery == null
      ? null
      : String(payload.searchQuery).trim().slice(0, 120) || null;
  if (productLike) {
    searchQuery = folded.slice(0, 80);
  } else if (!searchQuery && looksLikeProductSearch(message)) {
    searchQuery = (normalized?.rewrittenQuery || message).slice(0, 80);
  }

  const catalogNeedle =
    searchQuery && normalized?.searchTokens?.length
      ? `${searchQuery} ${normalized.searchTokens.slice(0, 8).join(' ')}`.trim()
      : searchQuery;

  const suggestions = (Array.isArray(payload.suggestions) ? payload.suggestions : [])
    .map((s) => String(s || '').trim())
    .filter(Boolean)
    .slice(0, 4);

  let actions = parseActions(payload.actions);
  const searched =
    productLike || !catalogNeedle ? [] : await runCatalogSearch(catalogNeedle);
  const productIds = [...new Set([...facts.productIds, ...searched])].slice(0, MAX_PRODUCTS);
  if (productLike && productIds.length === 0) {
    reply = missingProductReply(replyLocale);
  } else if (productLike && reply.length > 220) {
    reply = foundProductReply(replyLocale);
  }

  if (!shopping && /plan|plus|pro|feature|چۆن|how\b|why\b|who\b|taybat|mandyak/i.test(message)) {
    searchQuery = null;
  }
  const showCards = shopping || Boolean(searchQuery);
  const cards = showCards ? await productCards(productIds) : [];
  if (!showCards) {
    actions = actions.filter(
      (a) => a.type !== 'open_product' && a.type !== 'open_search' && a.type !== 'open_cart'
    );
  } else if (productLike) {
    actions = actions.filter((a) => a.type === 'open_product' || a.type === 'open_cart');
  }
  if (searchQuery && !cards.length && !actions.some((a) => a.type === 'open_search')) {
    actions = [{ type: 'open_search' as const, query: searchQuery }, ...actions];
  }
  const seen = new Set<string>();
  actions = actions
    .filter((a) => {
      const q = 'query' in a ? a.query : '';
      const pid = 'productId' in a ? a.productId : '';
      const key = `${a.type}|${q || ''}|${pid || ''}`;
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    })
    .slice(0, 6);

  reply = await polishKurdishReply(replyLocale, reply);
  return {
    reply,
    searchQuery: showCards ? searchQuery : null,
    productIds: showCards ? productIds : [],
    suggestions: cards.length ? suggestions.slice(0, 2) : suggestions,
    actions,
    cards,
    tookMs: Date.now() - started,
    modelUsed,
    dialectDetected: {
      family: payload.dialectFamily || normalized?.family || null,
      subDialect: payload.subDialect || normalized?.subDialect || null,
      uiLocale: replyLocale
    }
  };
}

async function polishKurdishReply(locale: UiLocale, reply: string): Promise<string> {
  if (locale !== 'ckb' && locale !== 'bad' && locale !== 'hac') return reply;
  const problems = kurdishReplyProblems(locale, reply);
  if (!problems.length || !geminiConfigured()) return normalizeKurdishText(reply);
  try {
    const fixed = await geminiGenerateJson<{ reply?: string }>({
      system: systemPrompt(locale),
      prompt: `Rewrite this reply into native ${locale === 'ckb' ? 'Sorani' : 'Badini'}. Keep the same facts. Do not add prices.\n${reply}`,
      temperature: 0.1,
      maxTokens: 420,
      timeoutMs: 18000,
      taskType: 'kurdish',
      dialect: locale === 'ckb' ? 'ckb' : 'badini',
    });
    const next = String(fixed.reply || '').trim();
    if (next && kurdishReplyProblems(locale, next).length <= problems.length) {
      return normalizeKurdishText(next);
    }
  } catch {
    /* keep the first reply */
  }
  return normalizeKurdishText(reply);
}

async function finishShopTurn(
  locale: UiLocale,
  turn: {
    reply: string;
    cards: AssistantReply['cards'];
    actions: Array<{ type: string; query?: string; productId?: string; orderId?: string }>;
    productIds: string[];
    openCheckout?: boolean;
    openPlus?: boolean;
    searchQuery?: string | null;
    suggestions?: string[];
    research?: boolean;
  },
  started: number
): Promise<AssistantReply> {
  let reply = turn.reply;
  if (turn.research && geminiConfigured()) {
    const allowed = (turn.cards || []).flatMap((card) => {
      if (!card) return [];
      if (card.type === 'product') return [card.price];
      if (card.type === 'compare') return card.rows.map((row) => row.price);
      if (card.type === 'cart') return [card.total];
      return [];
    });
    try {
      const drafted = await geminiGenerateJson<{ reply?: string }>({
        system: systemPrompt(locale),
        prompt: `Write one or two sentences about these shop facts. Use only these numbers: ${allowed.join(', ') || 'none'}.\n${JSON.stringify(turn.cards).slice(0, 2500)}`,
        temperature: 0.2,
        maxTokens: 280,
        timeoutMs: 20000,
        taskType: 'research',
        dialect: locale === 'bad' || locale === 'hac' ? 'badini' : 'ckb',
      });
      const next = String(drafted.reply || '').trim();
      if (next && inventedPrices(next, allowed).length === 0) reply = next;
    } catch (err: any) {
      console.warn('[ai-chat] research skip', err?.message || err);
    }
  }
  reply = await polishKurdishReply(locale, reply);
  const actions = parseActions(turn.actions);
  return {
    reply,
    searchQuery: turn.searchQuery || null,
    productIds: turn.productIds,
    suggestions: turn.suggestions || [],
    actions,
    cards: turn.cards,
    openCheckout: turn.openCheckout,
    openPlus: turn.openPlus,
    tookMs: Date.now() - started,
    modelUsed: Boolean(turn.research),
    dialectDetected: { family: null, subDialect: null, uiLocale: locale },
  };
}
