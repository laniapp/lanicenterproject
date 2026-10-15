/**
 * Browse diversity for dropship demo catalogs that repeat ~N products per image ASIN.
 * Round-robins buckets so home/newest pages show distinct titles/images first.
 */

export type DiversityRow = {
  id: string;
  image?: string | null;
  nameEn?: string | null;
};

export function imageAsinKey(image: string | null | undefined): string | null {
  const m = String(image || '').match(/amz-([a-z0-9]{10})-/i);
  return m ? m[1].toLowerCase() : null;
}

export function diversityBucketKey(row: DiversityRow): string {
  return imageAsinKey(row.image) || String(row.nameEn || '').trim().toLowerCase() || row.id;
}

/** Stable round-robin across buckets (first-seen bucket order). */
export function diversifyRoundRobinIds(rows: DiversityRow[]): string[] {
  const buckets = new Map<string, string[]>();
  const order: string[] = [];
  for (const r of rows) {
    const key = diversityBucketKey(r);
    let arr = buckets.get(key);
    if (!arr) {
      arr = [];
      buckets.set(key, arr);
      order.push(key);
    }
    arr.push(r.id);
  }
  const out: string[] = [];
  let progressed = true;
  while (progressed) {
    progressed = false;
    for (const key of order) {
      const arr = buckets.get(key);
      if (arr && arr.length) {
        out.push(arr.shift() as string);
        progressed = true;
      }
    }
  }
  return out;
}

/** Reorder already-mapped public products (e.g. discovery rails). */
export function diversifyPublicProducts(items: any[]): any[] {
  const byId = new Map(items.map((p) => [String(p?.id), p]));
  const ids = diversifyRoundRobinIds(
    items.map((p) => ({
      id: String(p?.id),
      image: p?.image,
      nameEn: p?.nameEn || p?.name,
    })),
  );
  return ids.map((id) => byId.get(id)).filter(Boolean);
}

type CacheEntry = { at: number; ids: string[] };
const idOrderCache = new Map<string, CacheEntry>();
const CACHE_TTL_MS = 60_000;

export function cachedDiversifiedIds(cacheKey: string, rows: DiversityRow[]): string[] {
  const ids = diversifyRoundRobinIds(rows);
  const hit = idOrderCache.get(cacheKey);
  const now = Date.now();
  // Never serve a prior id order when the input set changed (e.g. PUBLIC vs TEST lane).
  if (
    hit &&
    now - hit.at < CACHE_TTL_MS &&
    hit.ids.length === ids.length &&
    hit.ids[0] === ids[0] &&
    hit.ids[hit.ids.length - 1] === ids[ids.length - 1]
  ) {
    return hit.ids;
  }
  idOrderCache.set(cacheKey, { at: now, ids });
  if (idOrderCache.size > 32) {
    for (const [k, v] of idOrderCache) {
      if (now - v.at >= CACHE_TTL_MS) idOrderCache.delete(k);
    }
  }
  return ids;
}
