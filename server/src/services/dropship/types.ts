/** Fee-only / pay-per-order sources preferred. Amazon/eBay kept for legacy stubs. */
export const DROPSHIP_STORES = [
  'ALIEXPRESS',
  'DHGATE',
  'ALIBABA',
  'PRINTFUL',
  'CJ',
  'AMAZON',
  'EBAY',
  'OTHER'
] as const;
export type DropshipStore = (typeof DROPSHIP_STORES)[number];

export type DropshipPurchaseInput = {
  jobId: string;
  sourceStore: DropshipStore;
  sourceExternalId: string | null;
  sourceUrl: string | null;
  quantity: number;
  shipTo: {
    name: string;
    phone: string;
    governorate: string;
    district: string;
    landmark: string;
  };
};

export type DropshipPurchaseResult = {
  externalOrderId: string;
  raw?: unknown;
};

export type DropshipTrackingResult = {
  status: 'PURCHASED' | 'SHIPPED' | 'FAILED';
  trackingNumber?: string | null;
  trackingUrl?: string | null;
};

export interface DropshipAdapter {
  store: DropshipStore;
  configured(): boolean;
  purchase(input: DropshipPurchaseInput): Promise<DropshipPurchaseResult>;
  fetchTracking(externalOrderId: string): Promise<DropshipTrackingResult>;
}

export function parseDropshipStore(raw: unknown): DropshipStore | null {
  const v = String(raw || '').trim().toUpperCase();
  return (DROPSHIP_STORES as readonly string[]).includes(v) ? (v as DropshipStore) : null;
}

/** Infer store + external id from a product URL. */
export function parseSourceUrl(urlRaw: string): {
  store: DropshipStore | null;
  externalId: string | null;
  url: string;
} {
  const url = String(urlRaw || '').trim();
  if (!url) return { store: null, externalId: null, url: '' };
  try {
    const u = new URL(url);
    const host = u.hostname.replace(/^www\./, '').toLowerCase();
    if (host.includes('amazon.')) {
      const m =
        u.pathname.match(/\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i) ||
        u.searchParams.get('asin');
      const asin = typeof m === 'string' ? m : m?.[1] || null;
      return { store: 'AMAZON', externalId: asin ? asin.toUpperCase() : null, url };
    }
    if (host.includes('ebay.')) {
      const m = u.pathname.match(/\/itm\/(?:[^/]+\/)?(\d{6,})/i);
      return { store: 'EBAY', externalId: m?.[1] || null, url };
    }
    if (host.includes('aliexpress.')) {
      const m = u.pathname.match(/\/item\/(\d+)\.html/i);
      return { store: 'ALIEXPRESS', externalId: m?.[1] || null, url };
    }
    if (host.includes('dhgate.')) {
      const m = u.pathname.match(/\/product\/[^/]+\/(\d+)\.html/i);
      return { store: 'DHGATE', externalId: m?.[1] || null, url };
    }
    if (host.includes('alibaba.')) {
      const m = u.pathname.match(/\/product-detail\/[^_]+_(\d+)\.html/i);
      return { store: 'ALIBABA', externalId: m?.[1] || null, url };
    }
    if (host.includes('printful.')) {
      return { store: 'PRINTFUL', externalId: null, url };
    }
    if (host.includes('cjdropshipping.') || host.includes('cjdropship.')) {
      return { store: 'CJ', externalId: null, url };
    }
    return { store: 'OTHER', externalId: null, url };
  } catch {
    return { store: null, externalId: null, url };
  }
}
