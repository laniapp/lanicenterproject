import { prisma } from '../db.js';
import { pickVariantForQty, resolveVariantUnitPriceForQty } from '../utils/pricing.js';
import { findProductByPublicRef, publicProductId, resolveVariantId } from '../utils/productVariants.js';
import type { AssistantFacts } from './aiAssistantFacts.js';

export type AssistantVariantChoice = {
  id: string;
  label: string;
  price: number;
};

export type AssistantProductCard = {
  type: 'product';
  id: string;
  name: string;
  price: number;
  image: string | null;
  variantId?: string | null;
  variants?: AssistantVariantChoice[];
  brand?: string | null;
  stock?: number;
  wholesalePrice?: number | null;
  wholesaleMoq?: number | null;
  rating?: number | null;
  ratingCount?: number;
};

export type AssistantCartCard = {
  type: 'cart';
  total: number;
  count: number;
  lines: Array<{ id: string; name: string; qty: number; price: number }>;
};

export type AssistantOrderCard = {
  type: 'order';
  day: string;
  status: string;
  items: string;
  total: number;
};

export type AssistantCompareCard = {
  type: 'compare';
  rows: AssistantProductCard[];
};

export type AssistantReviewCard = {
  type: 'reviews';
  productId: string;
  name: string;
  average: number | null;
  count: number;
  summary: string;
};

export type AssistantAddressCard = {
  type: 'address';
  id: string;
  label: string;
  isDefault: boolean;
};

export type AssistantTrackCard = {
  type: 'track';
  orderId: string;
  status: string;
  steps: Array<{ status: string; at: string }>;
};

export type AssistantPlanCard = {
  type: 'plan';
  plan: 'FREE' | 'SHOP' | 'PLUS' | 'PRO';
};

export type AssistantCard =
  | AssistantProductCard
  | AssistantCartCard
  | AssistantOrderCard
  | AssistantCompareCard
  | AssistantReviewCard
  | AssistantAddressCard
  | AssistantTrackCard
  | AssistantPlanCard;

const variantInclude = {
  variants: {
    select: {
      id: true,
      sku: true,
      stock: true,
      stockReserved: true,
      isAvailable: true,
      retailPrice: true,
      wholesalePrice: true,
      dividerPrice: true,
      imageUrl: true,
      attributes: true,
    },
  },
} as const;

function variantChoiceLabel(variant: any): string {
  const attrs = variant?.attributes;
  if (attrs && typeof attrs === 'object' && !Array.isArray(attrs)) {
    const bits = Object.values(attrs).map((v) => String(v || '').trim()).filter(Boolean);
    if (bits.length) return bits.join(' · ').slice(0, 48);
  }
  return String(variant?.sku || '').slice(0, 48);
}

function productName(product: any): string {
  return String(product?.nameCkb || product?.nameEn || product?.nameAr || 'item').trim();
}

function productImage(product: any): string | null {
  const direct = String(product?.image || '').trim();
  if (direct) return direct;
  const fromVariant = (product?.variants || []).map((v: any) => String(v?.imageUrl || '').trim()).find(Boolean);
  return fromVariant || null;
}

function availableQty(variant: any): number {
  return Math.max(0, (Number(variant?.stock || 0) || 0) - (Number(variant?.stockReserved || 0) || 0));
}

export function cartCardFromFacts(facts: AssistantFacts): AssistantCartCard | null {
  if (!facts.cart.length) return null;
  const lines = facts.cart.map((c) => ({
    id: c.id,
    name: c.name,
    qty: c.qty,
    price: c.price,
  }));
  return {
    type: 'cart',
    total: lines.reduce((sum, line) => sum + line.price * line.qty, 0),
    count: lines.reduce((sum, line) => sum + line.qty, 0),
    lines,
  };
}

export function orderCardsFromFacts(facts: AssistantFacts): AssistantOrderCard[] {
  return facts.orders.slice(0, 3).map((o) => ({
    type: 'order',
    day: o.day,
    status: o.status,
    items: o.items,
    total: o.total,
  }));
}

export async function productCards(refs: string[]): Promise<AssistantProductCard[]> {
  const out: AssistantProductCard[] = [];
  for (const ref of refs.slice(0, 3)) {
    const product = await findProductByPublicRef(ref, { include: variantInclude });
    if (!product) continue;
    const variant = pickVariantForQty(product, 1);
    const price = Number(resolveVariantUnitPriceForQty(product, variant, 1).unitPrice || 0);
    const variants = (product.variants || []).slice(0, 6).map((v: any) => ({
      id: String(v.id),
      label: variantChoiceLabel(v),
      price: Number(resolveVariantUnitPriceForQty(product, v, 1).unitPrice || 0),
    }));
    out.push({
      type: 'product',
      id: publicProductId(product) || String(product.id),
      name: productName(product),
      price,
      image: productImage(product),
      variantId: variant?.id ? String(variant.id) : null,
      variants,
      brand: String(product.brand || '').trim() || null,
      stock: (product.variants || []).reduce((sum: number, v: any) => sum + availableQty(v), 0),
      wholesalePrice: variant?.wholesalePrice != null ? Number(variant.wholesalePrice) : null,
      wholesaleMoq: Number(product.wholesaleMoq || 0) || null,
    });
  }
  return out;
}

export async function listSellablePublicIds(limit: number): Promise<string[]> {
  const rows = await (prisma as any).product.findMany({
    where: { isAvailable: true },
    orderBy: { soldCount: 'desc' },
    take: Math.max(1, limit),
    include: variantInclude,
  });
  return rows
    .map((row: any) => publicProductId(row))
    .filter((id: string) => id.length > 0);
}

export async function addAssistantCartLine(
  buyerId: string,
  productRef: string
): Promise<{ ok: true; card: AssistantProductCard; qty: number } | { ok: false; reason: 'missing' | 'stock' }> {
  const product = await findProductByPublicRef(productRef, {
    where: { isAvailable: true },
    include: variantInclude,
  });
  if (!product) return { ok: false, reason: 'missing' };
  const variant = pickVariantForQty(product, 1);
  if (!variant?.id) return { ok: false, reason: 'stock' };
  const available = availableQty(variant);
  if (variant.isAvailable === false || available <= 0) return { ok: false, reason: 'stock' };

  const existing = await (prisma as any).cartItem.findFirst({
    where: { buyerId, productId: product.id, variantId: variant.id },
    select: { quantity: true },
  });
  const next = Math.min(available, Math.max(1, Number(existing?.quantity || 0) + 1));
  await (prisma as any).cartItem.upsert({
    where: {
      buyerId_productId_variantId: {
        buyerId,
        productId: product.id,
        variantId: variant.id,
      },
    },
    create: { buyerId, productId: product.id, variantId: variant.id, quantity: next },
    update: { quantity: next },
  });
  const price = Number(resolveVariantUnitPriceForQty(product, variant, next).unitPrice || 0);
  return {
    ok: true,
    qty: next,
    card: {
      type: 'product',
      id: publicProductId(product) || String(product.id),
      name: productName(product),
      price,
      image: productImage(product),
      variantId: String(variant.id),
    },
  };
}

/** Set an absolute quantity. Zero removes the line. */
export async function setAssistantCartQty(
  buyerId: string,
  productRef: string,
  qty: number,
  variantRef?: string | null
): Promise<{ ok: true; card: AssistantProductCard; qty: number } | { ok: false; reason: 'missing' | 'stock' }> {
  const product = await findProductByPublicRef(productRef, {
    where: { isAvailable: true },
    include: variantInclude,
  });
  if (!product) return { ok: false, reason: 'missing' };
  const wanted = Math.max(0, Math.floor(Number(qty) || 0));
  let variant = variantRef
    ? (product.variants || []).find((v: any) => String(v.id) === variantRef) || null
    : null;
  if (!variant && variantRef) {
    const resolved = await resolveVariantId(variantRef, product.id);
    variant = (product.variants || []).find((v: any) => String(v.id) === resolved) || null;
  }
  if (!variant) variant = pickVariantForQty(product, Math.max(1, wanted || 1));
  if (!variant?.id) return { ok: false, reason: 'stock' };
  if (wanted === 0) {
    await (prisma as any).cartItem.deleteMany({
      where: { buyerId, productId: product.id, variantId: variant.id },
    });
    return {
      ok: true,
      qty: 0,
      card: {
        type: 'product',
        id: publicProductId(product) || String(product.id),
        name: productName(product),
        price: Number(resolveVariantUnitPriceForQty(product, variant, 1).unitPrice || 0),
        image: productImage(product),
        variantId: String(variant.id),
      },
    };
  }
  const available = availableQty(variant);
  if (variant.isAvailable === false || available <= 0) return { ok: false, reason: 'stock' };
  const next = Math.min(available, wanted);
  await (prisma as any).cartItem.upsert({
    where: {
      buyerId_productId_variantId: {
        buyerId,
        productId: product.id,
        variantId: variant.id,
      },
    },
    create: { buyerId, productId: product.id, variantId: variant.id, quantity: next },
    update: { quantity: next },
  });
  return {
    ok: true,
    qty: next,
    card: {
      type: 'product',
      id: publicProductId(product) || String(product.id),
      name: productName(product),
      price: Number(resolveVariantUnitPriceForQty(product, variant, next).unitPrice || 0),
      image: productImage(product),
      variantId: String(variant.id),
    },
  };
}
