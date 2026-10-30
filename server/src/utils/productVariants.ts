import crypto from 'crypto';
import { prisma } from '../db.js';
import {
  normalizeMoqPriceTiers,
  legacyPricesFromTiers,
  mergeVariantPriceTiers,
  type MoqPriceRow
} from './pricing.js';

export type VariantInput = {
  id?: string;
  sku?: string;
  attributes?: Record<string, unknown> | null;
  color?: string | null;
  size?: string | null;
  titleEn?: string | null;
  titleCkb?: string | null;
  titleAr?: string | null;
  description?: string | null;
  customText?: string | null;
  imageUrl?: string | null;
  retailPrice?: number | string | null;
  wholesalePrice?: number | string | null;
  dividerPrice?: number | string | null;
  stock?: number | string | null;
  isAvailable?: boolean | string | null;
  priceTiers?: unknown;
  /** Sparse / positional override prices aligned to product MOQs */
  prices?: Array<number | string | null | undefined> | null;
};

export type NormalizedVariant = {
  id?: string;
  sku: string;
  attributes: Record<string, string>;
  titleEn: string | null;
  titleCkb: string | null;
  titleAr: string | null;
  description: string | null;
  customText: string | null;
  imageUrl: string | null;
  retailPrice: number;
  wholesalePrice: number | null;
  dividerPrice: number | null;
  stock: number;
  isAvailable: boolean;
  priceTiers: MoqPriceRow[] | null;
};

export const cartesianAttributes = (
  options: Record<string, string[]>
): Record<string, string>[] => {
  const keys = Object.keys(options).filter((k) => (options[k] || []).length > 0);
  if (!keys.length) return [{}];
  return keys.reduce<Record<string, string>[]>(
    (acc, key) => {
      const values = options[key];
      const next: Record<string, string>[] = [];
      for (const row of acc) {
        for (const val of values) {
          next.push({ ...row, [key]: val });
        }
      }
      return next;
    },
    [{}]
  );
};

export const parseAttributeOptions = (raw: unknown): Record<string, string[]> => {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return {};
  const out: Record<string, string[]> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
    const key = String(k || '').trim();
    if (!key) continue;
    const list = Array.isArray(v)
      ? v.map((x) => String(x || '').trim()).filter(Boolean)
      : String(v || '')
          .split(',')
          .map((x) => x.trim())
          .filter(Boolean);
    if (list.length) out[key] = [...new Set(list)];
  }
  return out;
};

/** Build options from legacy colors/size strings when attributeOptions missing. */
export const optionsFromLegacy = (colors?: string | null, size?: string | null) => {
  const opts: Record<string, string[]> = {};
  const colorList = String(colors || '')
    .split(/[,|]/)
    .map((s) => s.trim())
    .filter(Boolean);
  if (colorList.length) opts.Color = [...new Set(colorList)];
  const sizeList = String(size || '')
    .split(/[,|]/)
    .map((s) => s.trim())
    .filter(Boolean);
  if (sizeList.length) opts.Size = [...new Set(sizeList)];
  return opts;
};

/** Public item IDs are always `LC-` + 8 hex. Sellers cannot choose or edit them. */
export const PRODUCT_SKU_PREFIX = 'LC';
export const isCanonicalProductSku = (sku: string) =>
  /^LC-[0-9A-F]{8}$/i.test(String(sku || '').trim());

/** Any `XX-HEX` / `P-0001` style code → `LC-` + 8 hex. Null if it isn't an ID. */
export const canonicalizeProductSku = (raw: unknown): string | null => {
  const t = String(raw || '').trim().toUpperCase();
  if (!t) return null;
  if (isCanonicalProductSku(t)) return t;
  const hex = t.match(/^([A-Z]{1,4})-([0-9A-F]{6,12})$/);
  if (hex) {
    const tail = hex[2].length >= 8 ? hex[2].slice(0, 8) : hex[2].padStart(8, '0');
    return `${PRODUCT_SKU_PREFIX}-${tail}`;
  }
  const numeric = t.match(/^([A-Z]{1,4})-(\d{1,8})$/);
  if (numeric) {
    const tail = Number(numeric[2]).toString(16).toUpperCase().padStart(8, '0');
    return `${PRODUCT_SKU_PREFIX}-${tail}`;
  }
  return null;
};

export const looksLikeSkuId = (raw: unknown) =>
  canonicalizeProductSku(raw) != null ||
  /^[A-Z]{1,4}-[0-9A-F]{4,}$/i.test(String(raw || '').trim());

/** UUID v1–v5 shape (Prisma Product.id). */
export const isUuidLike = (raw: unknown) =>
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
    String(raw || '').trim()
  );

/** Public product id = primary variant SKU (`LC-XXXXXXXX`). Never editable by sellers. */
export const publicProductId = (product: any): string => {
  const variants = Array.isArray(product?.variants) ? product.variants : [];
  const agg = aggregateFromVariants(variants, product);
  const sku = canonicalizeProductSku(agg.sku) || String(agg.sku || '').trim();
  return sku || String(product?.id || '');
};

/** Resolve LC SKU or UUID → internal Product.id (UUID). */
export const resolveProductId = async (ref: unknown): Promise<string | null> => {
  const t = String(ref || '').trim();
  if (!t) return null;
  if (isUuidLike(t)) {
    const row = await (prisma as any).product.findUnique({
      where: { id: t },
      select: { id: true }
    });
    return row?.id || null;
  }
  const sku = canonicalizeProductSku(t) || t.toUpperCase();
  const variant = await (prisma as any).productVariant.findFirst({
    where: {
      OR: [{ sku }, { sku: { equals: t, mode: 'insensitive' } }]
    },
    select: { productId: true }
  });
  return variant?.productId || null;
};

/** Resolve many public refs (LC or UUID) → unique internal UUIDs. */
export const resolveProductIds = async (refs: unknown[]): Promise<string[]> => {
  const list = (Array.isArray(refs) ? refs : []).map((r) => String(r || '').trim()).filter(Boolean);
  if (!list.length) return [];
  const out: string[] = [];
  const seen = new Set<string>();
  const uuids: string[] = [];
  const skus: string[] = [];
  for (const t of list) {
    if (isUuidLike(t)) uuids.push(t);
    else skus.push(canonicalizeProductSku(t) || t.toUpperCase());
  }
  if (uuids.length) {
    const rows = await (prisma as any).product.findMany({
      where: { id: { in: [...new Set(uuids)] } },
      select: { id: true }
    });
    for (const r of rows) {
      if (!seen.has(r.id)) {
        seen.add(r.id);
        out.push(r.id);
      }
    }
  }
  if (skus.length) {
    const uniqueSkus = [...new Set(skus)];
    const rows = await (prisma as any).productVariant.findMany({
      where: { sku: { in: uniqueSkus } },
      select: { productId: true }
    });
    for (const r of rows) {
      const id = String(r.productId || '');
      if (id && !seen.has(id)) {
        seen.add(id);
        out.push(id);
      }
    }
  }
  return out;
};

/** Load a product by public LC id or internal UUID. */
export const findProductByPublicRef = async (
  ref: unknown,
  opts?: { where?: Record<string, unknown>; include?: unknown; select?: unknown }
) => {
  const id = await resolveProductId(ref);
  if (!id) return null;
  const args: Record<string, unknown> = {
    where: { id, ...(opts?.where || {}) }
  };
  if (opts?.include) args.include = opts.include;
  if (opts?.select) args.select = opts.select;
  return (prisma as any).product.findFirst(args);
};

/** Resolve variant ref (LC SKU or UUID) → ProductVariant.id. Optionally scoped to a product. */
export const resolveVariantId = async (
  ref: unknown,
  productId?: string | null
): Promise<string | null> => {
  const t = String(ref || '').trim();
  if (!t) return null;
  if (isUuidLike(t)) {
    const row = await (prisma as any).productVariant.findFirst({
      where: {
        id: t,
        ...(productId ? { productId } : {})
      },
      select: { id: true }
    });
    return row?.id || null;
  }
  const sku = canonicalizeProductSku(t) || t.toUpperCase();
  const row = await (prisma as any).productVariant.findFirst({
    where: {
      OR: [{ sku }, { sku: { equals: t, mode: 'insensitive' } }],
      ...(productId ? { productId } : {})
    },
    select: { id: true }
  });
  return row?.id || null;
};

export const allocateVariantSku = async (_sellerId?: string | null, _prefixHint?: string) => {
  for (let attempt = 0; attempt < 24; attempt += 1) {
    const hex = crypto.randomBytes(4).toString('hex').toUpperCase();
    const sku = `${PRODUCT_SKU_PREFIX}-${hex}`;
    const exists = await (prisma as any).productVariant.findUnique({ where: { sku } });
    if (!exists) return sku;
  }
  return `${PRODUCT_SKU_PREFIX}-${Date.now().toString(16).toUpperCase().slice(-8)}`;
};

/** Rewrite leftover `P-********` (and other prefixes) to `LC-********`. */
export const migrateLegacyVariantSkus = async () => {
  const rows = await (prisma as any).productVariant.findMany({
    select: { id: true, sku: true }
  });
  let updated = 0;
  for (const row of rows) {
    const current = String(row.sku || '').trim();
    if (isCanonicalProductSku(current)) continue;
    let next = canonicalizeProductSku(current) || (await allocateVariantSku());
    if (next.toUpperCase() === current.toUpperCase()) continue;
    for (let attempt = 0; attempt < 16; attempt += 1) {
      const clash = await (prisma as any).productVariant.findUnique({
        where: { sku: next },
        select: { id: true }
      });
      if (!clash || clash.id === row.id) break;
      next = await allocateVariantSku();
    }
    await (prisma as any).productVariant.update({
      where: { id: row.id },
      data: { sku: next }
    });
    updated += 1;
  }
  return updated;
};

const strOrNull = (v: unknown) => {
  const s = String(v ?? '').trim();
  return s || null;
};

const attrsFromRow = (row: VariantInput): Record<string, string> => {
  const attrs: Record<string, string> =
    row.attributes && typeof row.attributes === 'object' && !Array.isArray(row.attributes)
      ? Object.fromEntries(
          Object.entries(row.attributes).map(([k, v]) => [String(k), String(v ?? '').trim()])
        )
      : {};
  const color = strOrNull(row.color) || attrs.Color || attrs.color || '';
  const size = strOrNull(row.size) || attrs.Size || attrs.size || '';
  if (color) attrs.Color = color;
  if (size) attrs.Size = size;
  return attrs;
};

/** Derive product attributeOptions + legacy colors/size from free-form rows. */
export const deriveOptionsFromVariants = (variants: NormalizedVariant[]) => {
  const colors: string[] = [];
  const sizes: string[] = [];
  for (const v of variants) {
    const c = String(v.attributes?.Color || v.attributes?.color || '').trim();
    const s = String(v.attributes?.Size || v.attributes?.size || '').trim();
    if (c && !colors.includes(c)) colors.push(c);
    if (s && !sizes.includes(s)) sizes.push(s);
  }
  const attributeOptions: Record<string, string[]> = {};
  if (colors.length) attributeOptions.Color = colors;
  if (sizes.length) attributeOptions.Size = sizes;
  return {
    attributeOptions: Object.keys(attributeOptions).length ? attributeOptions : null,
    colors: colors.length ? colors.join(', ') : null,
    size: sizes.length ? sizes.join(', ') : null
  };
};

export const normalizeVariantRows = async (
  raw: unknown,
  opts: {
    sellerId: string | null;
    productPriceTiers?: unknown;
    fallbackRetail?: number;
    fallbackWholesale?: number | null;
    fallbackDivider?: number | null;
    fallbackStock?: number;
    attributeOptions?: Record<string, string[]>;
    legacyColors?: string | null;
    legacySize?: string | null;
    colorImages?: Record<string, string>;
    /** When true and raw is empty array, still return [] (caller adds default). */
    allowEmpty?: boolean;
  }
): Promise<NormalizedVariant[]> => {
  const list = Array.isArray(raw) ? (raw as VariantInput[]) : [];
  const productTiers = normalizeMoqPriceTiers(opts.productPriceTiers);
  const retailFallback =
    Number(opts.fallbackRetail ?? productTiers[0]?.price ?? 0) || 0;
  const wholesaleFallback =
    opts.fallbackWholesale == null || (opts.fallbackWholesale as unknown) === ''
      ? productTiers[1]?.price ?? null
      : Number(opts.fallbackWholesale) || 0;
  const dividerFallback =
    opts.fallbackDivider == null || (opts.fallbackDivider as unknown) === ''
      ? productTiers[2]?.price ?? null
      : Number(opts.fallbackDivider) || 0;
  const stockFallback = Math.max(0, Number(opts.fallbackStock ?? 0) || 0);
  const colorImages = opts.colorImages || {};

  const resolveImage = (attrs: Record<string, string>, explicit: string | null) => {
    if (explicit) return explicit;
    const colorSlug = attrs.Color || attrs.color || '';
    if (colorSlug && colorImages[colorSlug]) return colorImages[colorSlug];
    return null;
  };

  const resolvePrices = (row: VariantInput) => {
    // Prefer explicit priceTiers; else map positional `prices` onto product MOQs
    let rowTiers: unknown = row.priceTiers;
    if (
      (rowTiers == null || (Array.isArray(rowTiers) && !(rowTiers as any[]).length)) &&
      Array.isArray(row.prices)
    ) {
      rowTiers = productTiers.map((pt, i) => {
        const p = row.prices![i];
        if (p === '' || p == null) return { moq: pt.moq, price: null };
        return { moq: pt.moq, price: p };
      });
    }

    const merged = mergeVariantPriceTiers(productTiers, rowTiers);
    if (merged && merged.length) {
      const legacy = legacyPricesFromTiers(merged);
      return {
        retailPrice: legacy.retailPrice,
        wholesalePrice: legacy.wholesalePrice,
        dividerPrice: legacy.dividerPrice,
        priceTiers: merged
      };
    }

    // Full inherit — legacy columns from product defaults for older readers
    const inheritLegacy = productTiers.length
      ? legacyPricesFromTiers(productTiers)
      : {
          retailPrice: retailFallback,
          wholesalePrice: wholesaleFallback,
          dividerPrice: dividerFallback
        };
    return {
      retailPrice: Number(row.retailPrice ?? inheritLegacy.retailPrice) || 0,
      wholesalePrice:
        row.wholesalePrice == null || row.wholesalePrice === ''
          ? inheritLegacy.wholesalePrice
          : Number(row.wholesalePrice) || 0,
      dividerPrice:
        row.dividerPrice == null || row.dividerPrice === ''
          ? inheritLegacy.dividerPrice
          : Number(row.dividerPrice) || 0,
      priceTiers: null as MoqPriceRow[] | null
    };
  };

  // Explicit variants array (including empty) → free-form path, NO cartesian.
  if (Array.isArray(raw)) {
    if (!list.length) {
      if (opts.allowEmpty) return [];
      return [
        {
          sku: await allocateVariantSku(opts.sellerId),
          attributes: {},
          titleEn: null,
          titleCkb: null,
          titleAr: null,
          description: null,
          customText: null,
          imageUrl: null,
          retailPrice: retailFallback,
          wholesalePrice: wholesaleFallback,
          dividerPrice: dividerFallback,
          priceTiers: null,
          stock: stockFallback,
          isAvailable: true
        }
      ];
    }
    const out: NormalizedVariant[] = [];
    for (const row of list) {
      const attrs = attrsFromRow(row);
      // Keep a canonical LC- id when the row already has one (or P-HEX that
      // can be rewritten). Never mint a fresh id for an existing model.
      const sku =
        canonicalizeProductSku(row.sku) || (await allocateVariantSku(opts.sellerId));
      const explicit = String(row.imageUrl || '').trim() || null;
      const priced = resolvePrices(row);
      out.push({
        ...(row.id ? { id: String(row.id) } : {}),
        sku,
        attributes: attrs,
        titleEn: strOrNull(row.titleEn),
        titleCkb: strOrNull(row.titleCkb),
        titleAr: strOrNull(row.titleAr),
        description: strOrNull(row.description),
        customText: strOrNull(row.customText),
        imageUrl: resolveImage(attrs, explicit),
        retailPrice: priced.retailPrice,
        wholesalePrice: priced.wholesalePrice,
        dividerPrice: priced.dividerPrice,
        priceTiers: priced.priceTiers,
        stock: Math.max(0, Number(row.stock ?? stockFallback) || 0),
        isAvailable: !(row.isAvailable === false || row.isAvailable === 'false')
      });
    }
    return out;
  }

  // No variants in body → legacy matrix from attributeOptions / colors+size, or single default.
  const options =
    (opts.attributeOptions && Object.keys(opts.attributeOptions).length
      ? opts.attributeOptions
      : null) || optionsFromLegacy(opts.legacyColors, opts.legacySize);
  const combos = cartesianAttributes(options);
  const rows: NormalizedVariant[] = [];
  for (const attrs of combos) {
    rows.push({
      sku: await allocateVariantSku(opts.sellerId),
      attributes: attrs,
      titleEn: null,
      titleCkb: null,
      titleAr: null,
      description: null,
      customText: null,
      imageUrl: resolveImage(attrs, null),
      retailPrice: retailFallback,
      wholesalePrice: wholesaleFallback,
      dividerPrice: dividerFallback,
      priceTiers: null,
      stock: stockFallback,
      isAvailable: true
    });
  }
  return rows.length
    ? rows
    : [
        {
          sku: await allocateVariantSku(opts.sellerId),
          attributes: {},
          titleEn: null,
          titleCkb: null,
          titleAr: null,
          description: null,
          customText: null,
          imageUrl: null,
          retailPrice: retailFallback,
          wholesalePrice: wholesaleFallback,
          dividerPrice: dividerFallback,
          priceTiers: null,
          stock: stockFallback,
          isAvailable: true
        }
      ];
};

/** Replace all variants for a product (match by id/sku when possible). */
export const replaceProductVariants = async (
  productId: string,
  rows: NormalizedVariant[]
) => {
  const existing = await (prisma as any).productVariant.findMany({
    where: { productId },
    select: { id: true, sku: true }
  });
  const keepIds = new Set<string>();

  for (const row of rows) {
    const byId = row.id ? existing.find((e: any) => e.id === row.id) : null;
    const incomingSku = canonicalizeProductSku(row.sku) || row.sku;
    const bySku = existing.find(
      (e: any) =>
        e.sku === row.sku ||
        e.sku === incomingSku ||
        canonicalizeProductSku(e.sku) === incomingSku
    );
    const match = byId || bySku;
    const data = {
      sku: incomingSku,
      attributes: row.attributes || {},
      titleEn: looksLikeSkuId(row.titleEn) ? null : row.titleEn,
      titleCkb: looksLikeSkuId(row.titleCkb) ? null : row.titleCkb,
      titleAr: looksLikeSkuId(row.titleAr) ? null : row.titleAr,
      description: row.description,
      customText: row.customText,
      imageUrl: row.imageUrl,
      retailPrice: row.retailPrice,
      wholesalePrice: row.wholesalePrice,
      dividerPrice: row.dividerPrice,
      priceTiers: row.priceTiers,
      stock: row.stock,
      isAvailable: row.isAvailable
    };
    if (match) {
      keepIds.add(match.id);
      const lockedSku =
        canonicalizeProductSku(match.sku) ||
        canonicalizeProductSku(row.sku) ||
        match.sku;
      const { sku: _ignoredSku, ...rest } = data;
      await (prisma as any).productVariant.update({
        where: { id: match.id },
        data: {
          ...rest,
          ...(lockedSku && lockedSku !== match.sku ? { sku: lockedSku } : {})
        }
      });
    } else {
      // row.sku was allocated as LC-******** in normalizeVariantRows
      const created = await (prisma as any).productVariant.create({
        data: { productId, ...data }
      });
      keepIds.add(created.id);
    }
  }

  const toDelete = existing.filter((e: any) => !keepIds.has(e.id)).map((e: any) => e.id);
  if (toDelete.length) {
    await (prisma as any).productVariant.deleteMany({
      where: { id: { in: toDelete } }
    });
  }
};

export const variantAvailableStock = (v: any): number =>
  Math.max(0, (Number(v?.stock || 0) || 0) - (Number(v?.stockReserved || 0) || 0));

/**
 * Mode A (trackInventory=true, STOCK): enforce numeric qty.
 * Mode B (trackInventory=false) or DROPSHIP: status-only — ignore qty.
 */
export const productTracksInventory = (p: any): boolean => {
  if (!p) return true;
  if (String(p.fulfillmentMode || '').toUpperCase() === 'DROPSHIP') return false;
  if (p.trackInventory === false || p.trackInventory === 'false') return false;
  return true;
};

/** Sellable for buyers: status + (qty when tracking). */
export const productIsInStock = (p: any, stockTotal?: number): boolean => {
  if (p?.isAvailable === false) return false;
  if (!productTracksInventory(p)) return true;
  const total =
    stockTotal != null
      ? Math.max(0, Number(stockTotal) || 0)
      : Math.max(0, Number(aggregateFromVariants(p?.variants || [], p).stock) || 0);
  return total > 0;
};

/** Color / size / human title — not a leftover default SKU row. */
export const variantHasShopperIdentity = (v: any): boolean => {
  const attrs = v?.attributes && typeof v.attributes === 'object' ? v.attributes : {};
  const color = String(v?.color || attrs.Color || attrs.color || '').trim();
  const size = String(v?.size || attrs.Size || attrs.size || '').trim();
  const title = String(v?.titleEn || v?.titleCkb || v?.titleAr || '').trim();
  return Boolean(color || size || (title && !looksLikeSkuId(title)));
};

/**
 * Storefront list: drop nameless OOS placeholders when real models exist,
 * and put in-stock SKUs first so clients don't open on a red badge.
 */
export const publicVariantsForStorefront = (variants: any[] = []): any[] => {
  const list = Array.isArray(variants) ? [...variants] : [];
  const hasIdentity = list.some(variantHasShopperIdentity);
  const filtered = hasIdentity
    ? list.filter((v) => variantHasShopperIdentity(v) || variantAvailableStock(v) > 0)
    : list;
  filtered.sort((a, b) => {
    const stockDelta = variantAvailableStock(b) - variantAvailableStock(a);
    if (stockDelta !== 0) return stockDelta;
    const ident = Number(variantHasShopperIdentity(b)) - Number(variantHasShopperIdentity(a));
    if (ident !== 0) return ident;
    return 0;
  });
  return filtered;
};

export const aggregateFromVariants = (variants: any[] = [], product?: any) => {
  const list = Array.isArray(variants) ? variants : [];
  const available = list.filter((v) => v?.isAvailable !== false);
  const priced = available.length ? available : list;
  let minRetail = 0;
  let maxRetail = 0;
  let wholesale = 0;
  let divider = 0;
  let stock = 0;
  for (const v of priced) {
    const r = Number(v.retailPrice ?? 0) || 0;
    if (!minRetail || (r > 0 && r < minRetail)) minRetail = r;
    if (r > maxRetail) maxRetail = r;
    const w = Number(v.wholesalePrice ?? 0) || 0;
    if (w > 0) wholesale = wholesale || w;
    const d = Number(v.dividerPrice ?? 0) || 0;
    if (d > 0) divider = divider || d;
  }
  for (const v of list) {
    stock += variantAvailableStock(v);
  }
  const inStock = list.find((v) => variantAvailableStock(v) > 0 && v?.isAvailable !== false);
  const skuSource = inStock || list[0];
  const firstSku = canonicalizeProductSku(skuSource?.sku) || skuSource?.sku || null;
  const productTiers = Array.isArray(product?.priceTiers) ? product.priceTiers : null;
  return {
    sku: firstSku,
    retailPrice: minRetail,
    retailPriceUsd: minRetail,
    wholesalePrice: wholesale,
    wholesalePriceUsd: wholesale,
    dividerPrice: divider,
    dividerPriceUsd: divider,
    priceTiers: productTiers,
    stock,
    stockSuly: stock,
    stockErbil: 0,
    inStock: stock > 0,
    variantCount: list.length
  };
};

export const mapVariantPublic = (v: any, productPublicId?: string | null) => {
  const sku = canonicalizeProductSku(v.sku) || String(v.sku || '').trim() || null;
  return {
    // Public id is the immutable LC SKU (not the internal UUID).
    id: sku || v.id,
    productId: productPublicId || sku || v.productId,
    sku,
    attributes: v.attributes || {},
    titleEn: looksLikeSkuId(v.titleEn) ? null : v.titleEn || null,
    titleCkb: looksLikeSkuId(v.titleCkb) ? null : v.titleCkb || null,
    titleAr: looksLikeSkuId(v.titleAr) ? null : v.titleAr || null,
    description: v.description || null,
    customText: v.customText || null,
    color: v.attributes?.Color || v.attributes?.color || null,
    size: v.attributes?.Size || v.attributes?.size || null,
    imageUrl: v.imageUrl || null,
    retailPrice: Number(v.retailPrice ?? 0) || 0,
    wholesalePrice: v.wholesalePrice == null ? null : Number(v.wholesalePrice) || 0,
    dividerPrice: v.dividerPrice == null ? null : Number(v.dividerPrice) || 0,
    priceTiers: Array.isArray(v.priceTiers) ? v.priceTiers : null,
    stock: Math.max(0, Number(v.stock || 0) || 0),
    stockReserved: Math.max(0, Number(v.stockReserved || 0) || 0),
    isAvailable: v.isAvailable !== false,
    createdAt: v.createdAt,
    updatedAt: v.updatedAt
  };
};
