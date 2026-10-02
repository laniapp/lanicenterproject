/**
 * Shared MOQ price list (up to 5 tiers).
 * Empty / zero rows are ignored. All amounts are IQD.
 */
export type PriceTier = Array<{ tier: string; minQty: number; unitPrice: number }>;

export type MoqPriceRow = { moq: number; price: number };

const MAX_TIERS = 5;

/** Normalize raw API/UI rows → up to 5 valid {moq, price}, sorted by moq. */
export const normalizeMoqPriceTiers = (raw: unknown): MoqPriceRow[] => {
  const list = Array.isArray(raw) ? raw : [];
  const out: MoqPriceRow[] = [];
  const seen = new Set<number>();
  for (const row of list) {
    if (!row || typeof row !== 'object') continue;
    const moqRaw = (row as any).moq ?? (row as any).minQty ?? (row as any).qty;
    const priceRaw = (row as any).price ?? (row as any).unitPrice ?? (row as any).retailPrice;
    if (moqRaw === '' || moqRaw == null) continue;
    if (priceRaw === '' || priceRaw == null) continue;
    const moq = Math.max(1, Math.floor(Number(moqRaw) || 0));
    const price = Math.round(Number(priceRaw) || 0);
    if (!Number.isFinite(moq) || !Number.isFinite(price)) continue;
    if (price <= 0) continue;
    if (seen.has(moq)) continue;
    seen.add(moq);
    out.push({ moq, price });
    if (out.length >= MAX_TIERS) break;
  }
  out.sort((a, b) => a.moq - b.moq);
  return out;
};

/** Build tiers from priceTiers JSON, else legacy retail/wholesale/divider. */
export const buildPriceTiers = (p: any): PriceTier => {
  const fromJson = normalizeMoqPriceTiers(p?.priceTiers);
  if (fromJson.length) {
    return fromJson.map((row, i) => ({
      // Prefer human tier names so clients don't label every break "Retail".
      tier: i === 0 ? 'retail' : i === 1 ? 'wholesale' : 'divider',
      minQty: row.moq,
      unitPrice: row.price
    }));
  }

  const retail =
    Number(p.retailPrice ?? p.retailPriceUsd ?? p.basePriceUsd ?? 0) || 0;
  const wholesale =
    Number(p.wholesalePrice ?? p.wholesalePriceUsd ?? 0) || 0;
  const divider = Number(p.dividerPrice ?? p.dividerPriceUsd ?? 0) || 0;
  const wholesaleMoq = Math.max(1, Number(p.wholesaleMoq) || 1);
  const dividerMoq = Math.max(1, Number(p.dividerMoq) || 1);
  const tiers: PriceTier = [];
  if (retail > 0) tiers.push({ tier: 'retail', minQty: 1, unitPrice: retail });
  if (wholesale > 0) {
    tiers.push({ tier: 'wholesale', minQty: wholesaleMoq, unitPrice: wholesale });
  }
  if (divider > 0) {
    tiers.push({ tier: 'divider', minQty: dividerMoq, unitPrice: divider });
  }
  if (!tiers.length && retail >= 0) {
    tiers.push({ tier: 'retail', minQty: 1, unitPrice: retail });
  }
  tiers.sort((a, b) => a.minQty - b.minQty);
  return tiers;
};

/** First / lowest-MOQ unit price (list price). */
export const primaryUnitPrice = (p: any): number => {
  const tiers = buildPriceTiers(p);
  return Number(tiers[0]?.unitPrice || 0) || 0;
};

export const resolveUnitPriceForQty = (p: any, qty: number) => {
  const q = Math.max(1, Number(qty) || 1);
  const tiers = buildPriceTiers(p);
  let chosen = tiers[0] || { tier: 'retail', minQty: 1, unitPrice: 0 };
  for (const tier of tiers) {
    if (q >= tier.minQty) chosen = tier;
  }
  return chosen;
};

/**
 * Merge row price cells with product MOQ tiers.
 * - All blank → null (full inherit at runtime if product tiers change later)
 * - Any filled → full list using product MOQs; blank cells take product price at save time
 */
export const mergeVariantPriceTiers = (
  productTiersRaw: unknown,
  rowTiersRaw: unknown
): MoqPriceRow[] | null => {
  const productTiers = normalizeMoqPriceTiers(productTiersRaw);
  const rowList = Array.isArray(rowTiersRaw) ? rowTiersRaw : [];

  // Explicit null / empty array from client → full inherit
  if (rowTiersRaw == null || (Array.isArray(rowTiersRaw) && rowList.length === 0)) {
    return null;
  }

  const rowByMoq = new Map<number, number>();
  let anyFilled = false;
  for (const row of rowList) {
    if (!row || typeof row !== 'object') continue;
    const moqRaw = (row as any).moq ?? (row as any).minQty ?? (row as any).qty;
    const priceRaw = (row as any).price ?? (row as any).unitPrice;
    if (priceRaw === '' || priceRaw == null) continue;
    const price = Math.round(Number(priceRaw) || 0);
    if (!Number.isFinite(price) || price <= 0) continue;
    anyFilled = true;
    const moq =
      moqRaw === '' || moqRaw == null
        ? 0
        : Math.max(1, Math.floor(Number(moqRaw) || 0));
    if (moq >= 1) rowByMoq.set(moq, price);
  }

  // Also accept sparse positional prices aligned to product tier index
  for (let i = 0; i < Math.min(MAX_TIERS, rowList.length); i++) {
    const row = rowList[i];
    if (!row || typeof row !== 'object') continue;
    const priceRaw = (row as any).price ?? (row as any).unitPrice;
    if (priceRaw === '' || priceRaw == null) continue;
    const price = Math.round(Number(priceRaw) || 0);
    if (!Number.isFinite(price) || price <= 0) continue;
    anyFilled = true;
    const productMoq = productTiers[i]?.moq;
    if (productMoq && !rowByMoq.has(productMoq)) rowByMoq.set(productMoq, price);
  }

  if (!anyFilled) return null;
  if (!productTiers.length) {
    return normalizeMoqPriceTiers(
      [...rowByMoq.entries()].map(([moq, price]) => ({ moq, price }))
    );
  }

  return productTiers.map((pt) => ({
    moq: pt.moq,
    price: rowByMoq.has(pt.moq) ? (rowByMoq.get(pt.moq) as number) : pt.price
  }));
};

/** Merge variant + product so inherited priceTiers / MOQs apply. */
export const pricedVariantContext = (product: any, variant: any) => {
  const variantTiers = normalizeMoqPriceTiers(variant?.priceTiers);
  const productTiers = normalizeMoqPriceTiers(product?.priceTiers);
  return {
    ...variant,
    wholesaleMoq: product?.wholesaleMoq,
    dividerMoq: product?.dividerMoq,
    priceTiers: variantTiers.length ? variantTiers : productTiers.length ? productTiers : undefined,
    retailPrice: variant?.retailPrice ?? product?.retailPrice,
    wholesalePrice: variant?.wholesalePrice ?? product?.wholesalePrice,
    dividerPrice: variant?.dividerPrice ?? product?.dividerPrice
  };
};

/** Pick best variant for qty (cheapest unit among in-stock available variants). */
export const pickVariantForQty = (product: any, qty: number) => {
  const variants = Array.isArray(product?.variants) ? product.variants : [];
  if (!variants.length) return null;
  const q = Math.max(1, Number(qty) || 1);
  let best: any = null;
  let bestPrice = Number.POSITIVE_INFINITY;
  for (const v of variants) {
    if (v?.isAvailable === false) continue;
    const avail =
      Math.max(0, Number(v.stock || 0) || 0) -
      Math.max(0, Number(v.stockReserved || 0) || 0);
    if (avail < q) continue;
    const unit = resolveUnitPriceForQty(pricedVariantContext(product, v), q).unitPrice;
    if (unit < bestPrice) {
      bestPrice = unit;
      best = v;
    }
  }
  return best || variants.find((v: any) => v?.isAvailable !== false) || variants[0] || null;
};

/** Resolve unit price for a Product (SPU) using its best matching variant. */
export const resolveProductUnitPriceForQty = (product: any, qty: number) => {
  const pick = pickVariantForQty(product, qty);
  const priced = pick ? pricedVariantContext(product, pick) : product;
  return { ...resolveUnitPriceForQty(priced, qty), variant: pick };
};

/** Resolve unit price for an explicit SKU (preferred for cart/checkout). */
export const resolveVariantUnitPriceForQty = (product: any, variant: any, qty: number) => {
  if (!variant) return resolveProductUnitPriceForQty(product, qty);
  const priced = pricedVariantContext(product, variant);
  return { ...resolveUnitPriceForQty(priced, qty), variant };
};

/** Human label for a SKU (titles → Color/Size → sku). */
export const variantDisplayLabel = (variant: any, product?: any, locale = 'ckb') => {
  if (!variant) return '';
  const title =
    locale === 'ar'
      ? variant.titleAr || variant.titleEn || variant.titleCkb
      : locale === 'en'
        ? variant.titleEn || variant.titleCkb || variant.titleAr
        : variant.titleCkb || variant.titleEn || variant.titleAr;
  if (String(title || '').trim()) return String(title).trim();
  const attrs = variant.attributes && typeof variant.attributes === 'object' ? variant.attributes : {};
  const color = attrs.Color || attrs.color || variant.color || '';
  const size = attrs.Size || attrs.size || variant.size || '';
  const parts = [color, size].map((s) => String(s || '').trim()).filter(Boolean);
  if (parts.length) return parts.join(' / ');
  if (String(variant.sku || '').trim()) return String(variant.sku).trim();
  return String(product?.nameCkb || product?.nameEn || '').trim();
};

/** Sync legacy columns from MOQ list for older clients. */
export const legacyPricesFromTiers = (tiers: MoqPriceRow[]) => {
  const sorted = [...tiers].sort((a, b) => a.moq - b.moq);
  const retail = sorted[0]?.price ?? 0;
  const wholesale = sorted[1]?.price ?? null;
  const divider = sorted[2]?.price ?? null;
  const wholesaleMoq = sorted[1]?.moq ?? 1;
  const dividerMoq = sorted[2]?.moq ?? 1;
  return { retailPrice: retail, wholesalePrice: wholesale, dividerPrice: divider, wholesaleMoq, dividerMoq };
};
