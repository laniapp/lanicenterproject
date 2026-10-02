import { geminiConfigured, geminiGenerateJson } from '../geminiClient.js';
import { importDropshipDraft, type DropshipImportDraft } from './importDraft.js';
import { parseDropshipStore, type DropshipStore, DROPSHIP_STORES } from './types.js';

export type ExploreHit = {
  store: DropshipStore | 'ALIBABA';
  title: string;
  url: string;
  imageUrl: string | null;
  priceHint: number | null;
  currency: string | null;
  externalId: string | null;
  reason: string | null;
};

const STORE_HINTS: Record<string, string> = {
  AMAZON: 'amazon.com or amazon.ae',
  EBAY: 'ebay.com',
  ALIEXPRESS: 'aliexpress.com',
  ALIBABA: 'alibaba.com',
  OTHER: 'a major online marketplace'
};

/**
 * Explore marketplace products for a query via Gemini + Google Search grounding.
 * Falls back to a structured knowledge prompt if grounding is unavailable.
 */
export async function exploreMarketplaceProducts(input: {
  query: string;
  store?: string | null;
  limit?: number;
}): Promise<{ items: ExploreHit[]; engine: string; note: string | null }> {
  if (!geminiConfigured()) {
    return {
      items: [],
      engine: 'none',
      note: 'Local Gemini proxy disabled (GEMINI_ENABLED=0) — explore unavailable'
    };
  }
  const q = String(input.query || '').trim();
  if (q.length < 2) {
    return { items: [], engine: 'gemini', note: 'query_too_short' };
  }
  const limit = Math.min(12, Math.max(3, Number(input.limit) || 8));
  const storeRaw = String(input.store || '').trim().toUpperCase();
  const store =
    storeRaw === 'ALIBABA'
      ? 'ALIBABA'
      : parseDropshipStore(storeRaw) || (storeRaw ? 'OTHER' : null);
  const storeLine = store
    ? `Only return products sold on ${STORE_HINTS[store] || store}.`
    : 'Prefer Amazon, eBay, AliExpress, or Alibaba product pages.';

  const prompt = `
You help a marketplace admin find real products to list for dropshipping into Iraq (Lani Center).
Find up to ${limit} CURRENT buyable product listings for: "${q}"
${storeLine}

Rules:
- Each item MUST have a real https product URL (amazon / ebay / aliexpress / alibaba preferred).
- Prefer items with a clear title and price.
- Do not invent fake ASINs or URLs.
- currency is ISO like USD, EUR, AED.
- store is one of: AMAZON, EBAY, ALIEXPRESS, ALIBABA, OTHER.
- externalId is ASIN / eBay item id / Ali item id when known.

JSON shape:
{
  "items": [
    {
      "store": "AMAZON",
      "title": "...",
      "url": "https://...",
      "imageUrl": "https://... or null",
      "priceHint": 29.99,
      "currency": "USD",
      "externalId": "B0....",
      "reason": "why this fits"
    }
  ]
}
`.trim();

  let raw: any;
  let engine = 'gemini+search';
  try {
    raw = await geminiGenerateJson({
      prompt,
      googleSearch: true,
      temperature: 0.15,
      timeoutMs: 60000,
      system:
        'You are a careful product sourcing assistant. Prefer real live product pages. Output JSON only.'
    });
  } catch (err: any) {
    console.warn('[dropship:explore] grounded search failed, retry plain', err?.message || err);
    engine = 'gemini';
    raw = await geminiGenerateJson({
      prompt,
      googleSearch: false,
      temperature: 0.1,
      timeoutMs: 45000,
      system:
        'You are a careful product sourcing assistant. Output JSON only with real product URLs when possible.'
    });
  }

  const list = Array.isArray(raw?.items) ? raw.items : Array.isArray(raw) ? raw : [];
  const items: ExploreHit[] = [];
  for (const row of list) {
    if (!row || typeof row !== 'object') continue;
    const url = String((row as any).url || '').trim();
    if (!/^https?:\/\//i.test(url)) continue;
    const st = String((row as any).store || store || 'OTHER').trim().toUpperCase();
    const normalizedStore =
      st === 'ALIBABA'
        ? 'ALIBABA'
        : parseDropshipStore(st) || 'OTHER';
    const price = Number((row as any).priceHint);
    items.push({
      store: normalizedStore,
      title: String((row as any).title || '').trim().slice(0, 240) || url,
      url,
      imageUrl: String((row as any).imageUrl || '').trim().slice(0, 500) || null,
      priceHint: Number.isFinite(price) && price > 0 ? price : null,
      currency: String((row as any).currency || '').trim().slice(0, 8) || null,
      externalId: String((row as any).externalId || '').trim().slice(0, 64) || null,
      reason: String((row as any).reason || '').trim().slice(0, 200) || null
    });
    if (items.length >= limit) break;
  }

  return {
    items,
    engine,
    note: items.length ? null : 'no_results'
  };
}

export type AiImportResult = {
  draft: DropshipImportDraft;
  localized: {
    nameEn: string;
    nameCkb: string;
    nameAr: string;
    summaryEn: string;
    summaryCkb: string;
    summaryAr: string;
    brand: string;
    category: string;
    searchAliases: string;
  };
  suggestedPriceIqd: number | null;
  sourceCostIqd: number | null;
};

/**
 * Fetch public page metadata, then ask Gemini to write full en/ckb/ar catalog copy.
 */
export async function importDropshipWithAi(
  urlRaw: string,
  opts?: { usdIqdRate?: number }
): Promise<AiImportResult> {
  const draft = await importDropshipDraft(urlRaw);
  if (!geminiConfigured()) {
    return {
      draft,
      localized: {
        nameEn: draft.title || 'Product',
        nameCkb: draft.title || 'Product',
        nameAr: draft.title || 'Product',
        summaryEn: draft.title || '',
        summaryCkb: draft.title || '',
        summaryAr: draft.title || '',
        brand: 'Dropship',
        category: 'Dropship',
        searchAliases: ''
      },
      suggestedPriceIqd: null,
      sourceCostIqd: null,
    };
  }

  const rate = Math.max(1000, Number(opts?.usdIqdRate) || 1475);
  const prompt = `
Convert this marketplace product into a clean Lani Center catalog listing for Iraq shoppers.
Write natural English, Sorani Kurdish (ckb), and Arabic (ar). Do not transliterate poorly — use real Kurdish/Arabic retail wording.

Source:
- url: ${draft.url}
- store: ${draft.store}
- externalId: ${draft.externalId}
- scrapedTitle: ${draft.title}
- scrapedDescription: ${draft.description}
- scrapedImage: ${draft.imageUrl}
- scrapedPrice: ${draft.priceHint} ${draft.currency || ''}
- scrapeNote: ${draft.note}

Also suggest:
- sourceCostIqd: integer IQD estimate of source cost (use ${rate} IQD per 1 USD if currency is USD; convert others approximately)
- suggestedPriceIqd: integer IQD retail sell price with a healthy margin (about 15–35% over cost, round to nearest 250)

JSON:
{
  "nameEn": "",
  "nameCkb": "",
  "nameAr": "",
  "summaryEn": "2-4 sentence buyer description",
  "summaryCkb": "",
  "summaryAr": "",
  "brand": "",
  "category": "short English category",
  "searchAliases": "comma separated search words in en/ckb/ar/latin",
  "sourceCostIqd": 0,
  "suggestedPriceIqd": 0
}
`.trim();

  const loc = await geminiGenerateJson<any>({
    prompt,
    temperature: 0.25,
    timeoutMs: 60000,
    system:
      'You are a bilingual (en/ckb/ar) e-commerce copywriter for Iraqi Kurdistan retail. Output JSON only.'
  });

  const cost = Math.round(Number(loc?.sourceCostIqd) || 0);
  const price = Math.round(Number(loc?.suggestedPriceIqd) || 0);

  return {
    draft,
    localized: {
      nameEn: String(loc?.nameEn || draft.title || 'Product').trim().slice(0, 180),
      nameCkb: String(loc?.nameCkb || loc?.nameEn || draft.title || 'Product')
        .trim()
        .slice(0, 180),
      nameAr: String(loc?.nameAr || loc?.nameEn || draft.title || 'Product')
        .trim()
        .slice(0, 180),
      summaryEn: String(loc?.summaryEn || '').trim().slice(0, 2000),
      summaryCkb: String(loc?.summaryCkb || '').trim().slice(0, 2000),
      summaryAr: String(loc?.summaryAr || '').trim().slice(0, 2000),
      brand: String(loc?.brand || 'Dropship').trim().slice(0, 80) || 'Dropship',
      category: String(loc?.category || 'Dropship').trim().slice(0, 80) || 'Dropship',
      searchAliases: String(loc?.searchAliases || '').trim().slice(0, 400)
    },
    suggestedPriceIqd: price > 0 ? price : null,
    sourceCostIqd: cost > 0 ? cost : null
  };
}

export function supportedExploreStores(): string[] {
  return [...DROPSHIP_STORES, 'ALIBABA'];
}
