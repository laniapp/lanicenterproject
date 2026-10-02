import { prisma } from '../db.js';
import { clearSearchMemo } from './searchGuard.js';
import { arabicScriptToLatin, latinCompact } from './latinConceptAliases.js';
import {
  ensureRowEmbeddings,
  embedQuery,
  localEmbeddingsEnabled,
  LOCAL_EMBED_DIM,
  warmEmbeddingsInBackground
} from './localEmbedder.js';

export type SearchIndexRow = {
  id: string;
  /** Variant SKUs + barcode joined for identity matching. */
  sku: string;
  name: string;
  nameCkb: string;
  nameAr: string;
  brand: string;
  category: string;
  type: string;
  colors: string;
  size: string;
  summary: string;
  model: string;
  searchDocument: string;
  embedding: number[] | null;
};

type IndexState = {
  sellerId: string;
  generation: number;
  at: number;
  rows: SearchIndexRow[];
};

let state: IndexState | null = null;
let loading: Promise<IndexState> | null = null;

/** Latin surfaces so romanized queries match Arabic-script product names. */
function latinSurfaces(...parts: Array<string | null | undefined>): string[] {
  const out: string[] = [];
  for (const raw of parts) {
    const s = String(raw || '').trim();
    if (!s) continue;
    if (/[\u0600-\u06FF]/.test(s)) {
      const lat = arabicScriptToLatin(s);
      if (lat.length >= 3) out.push(lat);
      const compact = latinCompact(lat);
      if (compact.length >= 3) out.push(compact);
    } else {
      const compact = latinCompact(s);
      if (compact.length >= 3) out.push(compact);
    }
  }
  return [...new Set(out)];
}

export function buildSearchDocument(p: {
  sku?: string | null;
  barcode?: string | null;
  nameEn?: string | null;
  nameCkb?: string | null;
  nameAr?: string | null;
  brand?: string | null;
  category?: string | null;
  productType?: string | null;
  productModel?: string | null;
  colors?: string | null;
  size?: string | null;
  summary?: string | null;
  variants?: Array<{ sku?: string | null }> | null;
}): string {
  const variantSkus = Array.isArray(p.variants)
    ? p.variants.map((v) => String(v?.sku || '').trim()).filter(Boolean)
    : [];
  return [
    p.sku,
    p.barcode,
    ...variantSkus,
    p.nameEn,
    p.nameCkb,
    p.nameAr,
    p.brand,
    p.category,
    p.productType,
    p.productModel,
    p.colors,
    p.size,
    typeof p.summary === 'string' ? p.summary.slice(0, 400) : '',
    ...latinSurfaces(p.nameEn, p.nameCkb, p.nameAr, p.brand, p.category, p.productType)
  ]
    .map((s) => String(s || '').trim())
    .filter(Boolean)
    .join('\n');
}

function parseEmbedding(raw: unknown): number[] | null {
  if (!raw) return null;
  let arr = raw;
  if (typeof raw === 'string') {
    try {
      arr = JSON.parse(raw);
    } catch {
      return null;
    }
  }
  if (!Array.isArray(arr) || arr.length < 8 || arr.length > 4096) return null;
  const nums: number[] = [];
  for (const n of arr) {
    const v = Number(n);
    if (!Number.isFinite(v)) return null;
    nums.push(v);
  }
  return nums;
}

export function cosineSimilarity(a: number[], b: number[]): number {
  const n = Math.min(a.length, b.length);
  if (n === 0) return 0;
  let dot = 0;
  let na = 0;
  let nb = 0;
  for (let i = 0; i < n; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  if (na <= 0 || nb <= 0) return 0;
  return dot / (Math.sqrt(na) * Math.sqrt(nb));
}

async function loadIndex(scopeKey: string): Promise<IndexState> {
  // Marketplace-wide catalog (active sellers + optional platform/null seller).
  const products = await (prisma as any).product.findMany({
    where: {
      isAvailable: true,
      OR: [{ sellerId: null }, { seller: { isActive: true } }]
    },
    select: {
      id: true,
      barcode: true,
      nameEn: true,
      nameCkb: true,
      nameAr: true,
      brand: true,
      category: true,
      productType: true,
      productModel: true,
      colors: true,
      size: true,
      summary: true,
      searchDocument: true,
      searchEmbedding: true,
      variants: { select: { sku: true }, take: 48 }
    },
    orderBy: { updatedAt: 'desc' },
    take: 8000
  });

  const rows: SearchIndexRow[] = products.map((p: any) => {
    const variantSkus = Array.isArray(p.variants)
      ? p.variants.map((v: any) => String(v?.sku || '').trim()).filter(Boolean)
      : [];
    const skuBlob = [p.barcode, ...variantSkus].filter(Boolean).join(' ');
    // Always rebuild so Latin surfaces stay in sync with names (ignore stale DB doc).
    const doc = buildSearchDocument({ ...p, sku: skuBlob });
    return {
      id: p.id,
      sku: skuBlob,
      name: p.nameEn || p.nameCkb || p.nameAr || '',
      nameCkb: p.nameCkb || '',
      nameAr: p.nameAr || '',
      brand: p.brand || '',
      category: p.category || '',
      type: p.productType || '',
      colors: p.colors || '',
      size: p.size || '',
      summary: String(p.summary || '').slice(0, 160),
      model: p.productModel || '',
      searchDocument: doc,
      embedding: parseEmbedding(p.searchEmbedding)
    };
  });

  return {
    sellerId: scopeKey,
    generation: (state?.generation || 0) + 1,
    at: Date.now(),
    rows
  };
}

/** Marketplace-wide search index key (not a single seller). */
export const MARKETPLACE_SEARCH_SCOPE = 'marketplace';

/** Get hot search index (singleflight). Soft TTL 2 min. */
export async function getSearchIndex(
  scopeKey: string = MARKETPLACE_SEARCH_SCOPE
): Promise<SearchIndexRow[]> {
  if (state?.sellerId === scopeKey && Date.now() - state.at < 600_000) {
    return state.rows;
  }
  if (!loading) {
    loading = loadIndex(scopeKey)
      .then((next) => {
        state = next;
        if (localEmbeddingsEnabled()) {
          // Defer warm so lexicon search stays fast on the event loop.
          setTimeout(() => warmEmbeddingsInBackground(next.rows), 20_000);
        }
        return next;
      })
      .finally(() => {
        loading = null;
      });
  }
  const next = await loading;
  return next.rows;
}

export function invalidateSearchIndex(reason = 'write'): void {
  state = null;
  clearSearchMemo();
  console.info('[searchIndex] invalidated', reason);
}

/**
 * Local dense retrieval (ONNX e5-small). Cosine against in-memory / disk-cached vectors.
 * No cloud AI.
 */
export async function semanticTopK(
  q: string,
  rows: Array<{
    id: string;
    embedding?: number[] | null;
    searchDocument?: string | null;
    name?: string | null;
    nameCkb?: string | null;
    nameAr?: string | null;
    brand?: string | null;
    category?: string | null;
    summary?: string | null;
  }>,
  k = 24,
  minSim = 0.32
): Promise<Array<{ id: string; score: number }>> {
  if (!localEmbeddingsEnabled() || !rows.length) return [];
  const query = String(q || '').trim();
  if (query.length < 8) return [];

  const qVec = await embedQuery(query);
  if (!qVec) return [];

  // Prefer precomputed / disk-cached vectors only — never ONNX-batch during a request.
  await ensureRowEmbeddings(rows, { maxCompute: 0, persistDisk: false });
  if (state?.rows?.length) {
    const byId = new Map(state.rows.map((r) => [r.id, r]));
    for (const r of rows) {
      if (!r.embedding || r.embedding.length !== LOCAL_EMBED_DIM) continue;
      const hot = byId.get(r.id);
      if (hot && (!hot.embedding || hot.embedding.length !== LOCAL_EMBED_DIM)) {
        hot.embedding = r.embedding;
      }
    }
  }

  const scored: Array<{ id: string; score: number }> = [];
  for (const r of rows) {
    if (!r.embedding || r.embedding.length !== LOCAL_EMBED_DIM) continue;
    const sim = cosineSimilarity(qVec, r.embedding);
    if (sim >= minSim) scored.push({ id: r.id, score: sim });
  }
  scored.sort((a, b) => b.score - a.score);
  return scored.slice(0, k);
}

/** Persist search document for one product (no cloud embeddings). */
export async function refreshProductSearchFields(productId: string): Promise<void> {
  const p = await (prisma as any).product.findUnique({
    where: { id: productId },
    include: { variants: { select: { sku: true }, take: 48 } }
  });
  if (!p) return;
  const variantSkus = Array.isArray(p.variants)
    ? p.variants.map((v: any) => String(v?.sku || '').trim()).filter(Boolean)
    : [];
  const skuBlob = [p.barcode, ...variantSkus].filter(Boolean).join(' ');
  const doc = buildSearchDocument({ ...p, sku: skuBlob });
  await (prisma as any).product.update({
    where: { id: productId },
    data: {
      searchDocument: doc
    }
  });
  invalidateSearchIndex('product-refresh');
}
