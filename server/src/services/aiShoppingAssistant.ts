import { ENV } from '../config/env.js';
import { geminiConfigured, geminiGenerateJson } from './geminiClient.js';
import {
  expandDialectSearchAliases,
  resolveUiLocale,
  shoppingGlossaryPromptBlock,
  type UiLocale
} from './kurdishDialects.js';
import { geminiNormalizeDialectQuery } from './geminiDialectNormalize.js';
import { normalizeKurdishText } from './kurdishNormalize.js';
import { buildKurdishSystemPrompt } from './kurdishPrompts.js';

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
  | { type: 'open_plus' };

export type AssistantReply = {
  reply: string;
  searchQuery: string | null;
  productIds: string[];
  suggestions: string[];
  actions: AssistantAction[];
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

const MAX_HISTORY = 12;
const MAX_MSG_LEN = 1200;
const MAX_PRODUCTS = 8;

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
      return 'Badînî (Bahdinani) Kurdish — prefer Arabic script if user used it, else clear Badînî';
    case 'hac':
      return 'Hawrami / Hewramî Kurdish (Arabic script)';
    case 'en':
      return 'English';
    case 'ckb':
    default:
      return 'Central Kurdish Sorani using Arabic (Sorani) script';
  }
}

function systemPrompt(locale: UiLocale): string {
  const kurdish =
    locale === 'ckb' || locale === 'bad' || locale === 'hac'
      ? buildKurdishSystemPrompt(locale === 'ckb' ? 'ckb' : 'badini')
      : '';
  return [
    kurdish,
    'Lani Assistant (Iraq/Kurdistan marketplace). Help find products, COD, orders, wallets.',
    `Reply in ${replyLanguageName(locale)}. Dialect-accurate. Prices IQD.`,
    'Never invent order IDs/tracking/stock. searchQuery = short catalog keywords.',
    'open_support only for humans; open_plus for Market Plus quota.',
    shoppingGlossaryPromptBlock(locale),
    'JSON only: reply, searchQuery|null, suggestions[<=4], actions[], dialectFamily, subDialect.',
    'actions: open_search|open_product|open_cart|open_orders|open_support|open_wishlist|open_plus.',
  ]
    .filter(Boolean)
    .join('\n');
}

function chatDialectNormalizeEnabled(): boolean {
  const v = String(ENV.AI_CHAT_DIALECT_NORMALIZE ?? '0')
    .trim()
    .toLowerCase();
  return v === '1' || v === 'true' || v === 'on';
}

function assistantTaskDialect(locale: UiLocale): {
  taskType: 'fast' | 'kurdish';
  dialect: string;
} {
  if (locale === 'ckb') return { taskType: 'kurdish', dialect: 'ckb' };
  if (locale === 'bad' || locale === 'hac') {
    return { taskType: 'kurdish', dialect: 'badini' };
  }
  return { taskType: 'fast', dialect: 'ckb' };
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
      type === 'open_plus'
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

function fallbackReply(locale: UiLocale, userText: string): ModelPayload {
  const q = userText.trim().slice(0, 80);
  if (locale === 'kmr') {
    return {
      reply:
        'Alîkarê AI niha berdest nîne. Tu dikarî rasterast li hilberan bigere an jî piştgiriya mirovî veke.',
      searchQuery: q.length >= 2 ? q : null,
      suggestions: ['Lêgerîna hilberan', 'Fermanên min', 'Piştgirî'],
      actions: q.length >= 2 ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  if (locale === 'bad' || locale === 'hac' || locale === 'ckb') {
    return {
      reply:
        'یاریدەدەری زیرەک ئێستا بەردەست نییە. دەتوانیت ڕاستەوخۆ بگەڕێیت یان پشتگیری مرۆیی بکەیتەوە.',
      searchQuery: q.length >= 2 ? q : null,
      suggestions: ['گەڕان بۆ بەرهەم', 'داواکارییەکان', 'پشتگیری'],
      actions: q.length >= 2 ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  if (locale === 'ar') {
    return {
      reply:
        'المساعد الذكي غير متاح مؤقتاً. يمكنك البحث مباشرة عن المنتجات أو فتح الدعم البشري.',
      searchQuery: q.length >= 2 ? q : null,
      suggestions: ['ابحث عن منتجات', 'الطلبات', 'الدعم'],
      actions: q.length >= 2 ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
    };
  }
  return {
    reply:
      'AI assistant is temporarily unavailable. You can search products directly or open human support.',
    searchQuery: q.length >= 2 ? q : null,
    suggestions: ['Search products', 'My orders', 'Support'],
    actions: q.length >= 2 ? [{ type: 'open_search', query: q }] : [{ type: 'open_support' }]
  };
}

/**
 * Shopping AI chatbot — dialect-aware (Gemini), classical catalog search.
 */
export async function runShoppingAssistant(opts: {
  message: string;
  history?: unknown;
  locale?: string;
}): Promise<AssistantReply> {
  const started = Date.now();
  const locale = resolveUiLocale(opts.locale);
  const message = String(opts.message || '').trim().slice(0, MAX_MSG_LEN);
  if (message.length < 1) {
    throw Object.assign(new Error('Message required'), {
      status: 400,
      errorKey: 'err_ai_chat_empty'
    });
  }

  const history = sanitizeTurns(opts.history);
  // Cheap path: local lexicon only (skips a full AI round-trip per chat turn).
  const normalized = chatDialectNormalizeEnabled()
    ? await geminiNormalizeDialectQuery(message, locale)
    : {
        family: null as string | null,
        subDialect: null as string | null,
        uiLocale: locale,
        searchTokens: expandDialectSearchAliases(message),
        rewrittenQuery: message,
      };
  const replyLocale = normalized?.uiLocale || locale;

  let modelUsed = false;
  let payload: ModelPayload;

  if (geminiConfigured()) {
    try {
      const transcript = [
        ...history.map((t) => `${t.role.toUpperCase()}: ${t.content}`),
        `USER: ${message}`,
        normalized
          ? `DIALECT_HINT: family=${normalized.family || '?'} sub=${normalized.subDialect || '?'} tokens=${(normalized.searchTokens || []).slice(0, 12).join(', ')}`
          : ''
      ]
        .filter(Boolean)
        .join('\n');
      const route = assistantTaskDialect(replyLocale);
      payload = await geminiGenerateJson<ModelPayload>({
        system: systemPrompt(replyLocale),
        prompt: `Conversation (oldest → newest):\n${transcript}\n\nRespond with JSON for the latest user message.`,
        temperature: 0.35,
        maxTokens: 750,
        timeoutMs: 28000,
        taskType: route.taskType,
        dialect: route.dialect,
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
  const reply =
    replyLocale === 'ckb' || replyLocale === 'bad' || replyLocale === 'hac'
      ? normalizeKurdishText(replyRaw)
      : replyRaw;
  let searchQuery =
    payload.searchQuery == null
      ? null
      : String(payload.searchQuery).trim().slice(0, 120) || null;
  if (!searchQuery && normalized?.rewrittenQuery) {
    searchQuery = normalized.rewrittenQuery;
  }
  if (!searchQuery && /find|search|گەڕان|ابحث|موبایل|phone|sofa|laptop|mobîl|telefon/i.test(message)) {
    searchQuery = (normalized?.rewrittenQuery || message).slice(0, 80);
  }

  // Prefer dialect-normalized token bag for catalog recall when available.
  const catalogNeedle =
    normalized && normalized.searchTokens.length
      ? `${searchQuery || ''} ${normalized.searchTokens.join(' ')}`.trim()
      : searchQuery;

  const suggestions = (Array.isArray(payload.suggestions) ? payload.suggestions : [])
    .map((s) => String(s || '').trim())
    .filter(Boolean)
    .slice(0, 4);

  let actions = parseActions(payload.actions);
  const productIds = catalogNeedle ? await runCatalogSearch(catalogNeedle) : [];

  if (searchQuery && !actions.some((a) => a.type === 'open_search')) {
    actions = [
      { type: 'open_search' as const, query: searchQuery },
      ...actions
    ];
  }
  // Dedupe identical action types (fallback + search inject used to double open_search).
  const seen = new Set<string>();
  actions = actions.filter((a) => {
    const q = 'query' in a ? a.query : '';
    const pid = 'productId' in a ? a.productId : '';
    const key = `${a.type}|${q || ''}|${pid || ''}`;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  }).slice(0, 6);

  return {
    reply,
    searchQuery,
    productIds,
    suggestions,
    actions,
    tookMs: Date.now() - started,
    modelUsed,
    dialectDetected: {
      family: payload.dialectFamily || normalized?.family || null,
      subDialect: payload.subDialect || normalized?.subDialect || null,
      uiLocale: replyLocale
    }
  };
}
