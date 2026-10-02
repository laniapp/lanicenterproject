import { parseSourceUrl, parseDropshipStore } from './types.js';

export type DropshipImportDraft = {
  store: string | null;
  externalId: string | null;
  url: string;
  title: string | null;
  description: string | null;
  imageUrl: string | null;
  /** Extra gallery image URLs when the page exposes them. */
  imageUrls: string[];
  /** Product video when og:video / twitter:player is present. */
  videoUrl: string | null;
  priceHint: number | null;
  currency: string | null;
  note: string | null;
};

/**
 * Best-effort public metadata from a product URL (no login, no paid APIs).
 * Sites often block scrapers — always fail soft so seller can fill fields manually.
 */
export async function importDropshipDraft(urlRaw: string): Promise<DropshipImportDraft> {
  const parsed = parseSourceUrl(urlRaw);
  const base: DropshipImportDraft = {
    store: parsed.store,
    externalId: parsed.externalId,
    url: parsed.url || String(urlRaw || '').trim(),
    title: null,
    description: null,
    imageUrl: null,
    imageUrls: [],
    videoUrl: null,
    priceHint: null,
    currency: null,
    note: null
  };
  if (!base.url || !/^https?:\/\//i.test(base.url)) {
    return { ...base, note: 'invalid_url' };
  }

  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 8000);
    const res = await fetch(base.url, {
      signal: ctrl.signal,
      headers: {
        'User-Agent':
          'Mozilla/5.0 (compatible; LaniCenterDropshipImport/1.0; +https://lanicenter.com)',
        Accept: 'text/html,application/xhtml+xml'
      },
      redirect: 'follow'
    });
    clearTimeout(timer);
    if (!res.ok) {
      return { ...base, note: `fetch_${res.status}` };
    }
    const html = await res.text();
    const title =
      matchMeta(html, 'og:title') ||
      matchMeta(html, 'twitter:title') ||
      (html.match(/<title[^>]*>([^<]+)<\/title>/i)?.[1] || '').trim() ||
      null;
    const description =
      matchMeta(html, 'og:description') ||
      matchMeta(html, 'twitter:description') ||
      matchMeta(html, 'description') ||
      null;
    const imageUrl =
      matchMeta(html, 'og:image') || matchMeta(html, 'twitter:image') || null;
    const imageUrls = collectImageUrls(html, imageUrl);
    const videoUrl =
      matchMeta(html, 'og:video') ||
      matchMeta(html, 'og:video:url') ||
      matchMeta(html, 'twitter:player:stream') ||
      matchMeta(html, 'twitter:player') ||
      null;
    const priceRaw =
      matchMeta(html, 'og:price:amount') ||
      matchMeta(html, 'product:price:amount') ||
      null;
    const currency =
      matchMeta(html, 'og:price:currency') ||
      matchMeta(html, 'product:price:currency') ||
      null;
    const priceHint = priceRaw != null ? Number(priceRaw) : NaN;
    return {
      ...base,
      title: title ? title.slice(0, 200) : null,
      description: description ? description.slice(0, 1500) : null,
      imageUrl: imageUrl ? imageUrl.slice(0, 500) : null,
      imageUrls,
      videoUrl: videoUrl && /^https?:\/\//i.test(videoUrl) ? videoUrl.slice(0, 500) : null,
      priceHint: Number.isFinite(priceHint) ? priceHint : null,
      currency: currency ? currency.slice(0, 8) : null,
      note: title ? null : 'parsed_partial'
    };
  } catch (err: any) {
    return { ...base, note: String(err?.message || 'fetch_failed').slice(0, 120) };
  }
}

function matchMeta(html: string, prop: string): string | null {
  const re = new RegExp(
    `<meta[^>]+(?:property|name)=["']${prop}["'][^>]+content=["']([^"']+)["']`,
    'i'
  );
  const re2 = new RegExp(
    `<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']${prop}["']`,
    'i'
  );
  return html.match(re)?.[1]?.trim() || html.match(re2)?.[1]?.trim() || null;
}

function collectImageUrls(html: string, primary: string | null): string[] {
  const out: string[] = [];
  const seen = new Set<string>();
  const push = (u: string | null | undefined) => {
    const url = String(u || '').trim();
    if (!/^https?:\/\//i.test(url)) return;
    if (seen.has(url)) return;
    seen.add(url);
    out.push(url.slice(0, 500));
  };
  push(primary);
  const ogAll = html.matchAll(
    /<meta[^>]+(?:property|name)=["']og:image(?::secure_url)?["'][^>]+content=["']([^"']+)["']/gi
  );
  for (const m of ogAll) push(m[1]);
  const jsonImages = html.match(
    /"image"\s*:\s*\[([^\]]{0,4000})\]/i
  )?.[1];
  if (jsonImages) {
    for (const m of jsonImages.matchAll(/https?:\\\/\\\/[^"\\]+|https?:\/\/[^"\s]+/g)) {
      push(m[0].replace(/\\\//g, '/'));
    }
  }
  return out.slice(0, 8);
}

export function normalizeDropshipProductFields(body: any): {
  fulfillmentMode: string;
  sourceStore: string | null;
  sourceUrl: string | null;
  sourceExternalId: string | null;
  sourceCurrency: string | null;
  sourceCostIqd: number | null;
  dropshipStatus: string;
} {
  const mode = String(body?.fulfillmentMode || 'STOCK').trim().toUpperCase();
  const fulfillmentMode = mode === 'DROPSHIP' ? 'DROPSHIP' : 'STOCK';
  if (fulfillmentMode !== 'DROPSHIP') {
    return {
      fulfillmentMode: 'STOCK',
      sourceStore: null,
      sourceUrl: null,
      sourceExternalId: null,
      sourceCurrency: null,
      sourceCostIqd: null,
      dropshipStatus: 'READY'
    };
  }
  const url = String(body?.sourceUrl || '').trim() || null;
  const parsed = url ? parseSourceUrl(url) : { store: null, externalId: null, url: '' };
  const store =
    parseDropshipStore(body?.sourceStore) || parsed.store || 'OTHER';
  const externalId =
    String(body?.sourceExternalId || '').trim() || parsed.externalId || null;
  const cost = Number(body?.sourceCostIqd);
  const statusRaw = String(body?.dropshipStatus || 'READY').trim().toUpperCase();
  const dropshipStatus = ['READY', 'PAUSED', 'ERROR'].includes(statusRaw)
    ? statusRaw
    : 'READY';
  return {
    fulfillmentMode: 'DROPSHIP',
    sourceStore: store,
    sourceUrl: url || parsed.url || null,
    sourceExternalId: externalId,
    sourceCurrency: String(body?.sourceCurrency || '').trim().slice(0, 8) || null,
    sourceCostIqd: Number.isFinite(cost) && cost > 0 ? cost : null,
    dropshipStatus
  };
}
