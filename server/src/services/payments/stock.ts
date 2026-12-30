// File: server/src/services/payments/stock.ts
import { prisma } from '../../db.js';

/** Soft-reserve / finalize lines keyed by SKU when possible. */
export type ReserveLine = {
  productId: string;
  quantity: number;
  variantId?: string | null;
};

const availableOnVariant = (v: { stock?: number; stockReserved?: number; isAvailable?: boolean }) => {
  if (v?.isAvailable === false) return 0;
  return Math.max(
    0,
    (Number(v.stock || 0) || 0) - (Number(v.stockReserved || 0) || 0)
  );
};

async function resolveVariant(line: ReserveLine) {
  const variantId = String(line.variantId || '').trim();
  if (variantId) {
    const v = await (prisma as any).productVariant.findUnique({ where: { id: variantId } });
    if (v && (!line.productId || v.productId === line.productId)) return v;
  }
  // Legacy: first available in-stock variant for the product.
  const productId = String(line.productId || '').trim();
  if (!productId) return null;
  const variants = await (prisma as any).productVariant.findMany({
    where: { productId, isAvailable: true },
    orderBy: { createdAt: 'asc' }
  });
  return (
    variants.find((v: any) => availableOnVariant(v) >= Math.max(1, Number(line.quantity) || 1)) ||
    variants[0] ||
    null
  );
}

/**
 * Soft-reserve: increase ProductVariant.stockReserved.
 * Quantity is not capped by on-hand stock (wholesale / large orders allowed).
 */
export async function reserveStock(lines: ReserveLine[]) {
  for (const line of lines) {
    const qty = Math.min(9_000_000, Math.max(1, Number(line.quantity) || 1));
    const variant = await resolveVariant(line);
    if (!variant) {
      throw new Error('One or more products are unavailable.');
    }
    const product = await (prisma as any).product.findUnique({ where: { id: variant.productId } });
    if (!product || product.isAvailable === false) {
      throw new Error('One or more products are unavailable.');
    }

    // Mode B / DROPSHIP: status-only — do not soft-reserve qty.
    const tracks =
      String(product.fulfillmentMode || '').toUpperCase() !== 'DROPSHIP' &&
      product.trackInventory !== false;
    if (!tracks) continue;

    const result = await prisma.$executeRaw`
      UPDATE product_variants
      SET "stockReserved" = "stockReserved" + ${qty}
      WHERE id = ${variant.id}
        AND "isAvailable" = true
    `;
    if (!result || Number(result) < 1) {
      throw new Error('One or more products are unavailable.');
    }
  }
}

export async function releaseStock(lines: ReserveLine[]) {
  for (const line of lines) {
    const qty = Math.max(1, Number(line.quantity) || 1);
    const variant = await resolveVariant(line);
    if (!variant) continue;
    await prisma.$executeRaw`
      UPDATE product_variants
      SET "stockReserved" = GREATEST(0, "stockReserved" - ${qty})
      WHERE id = ${variant.id}
    `;
  }
}

/**
 * Deduct on-hand stock after the soft reservation was already released
 * (buyer cancel, then the provider still captured the payment).
 * Does not touch stockReserved, so another buyer's hold stays intact.
 */
export async function deductOnHand(lines: ReserveLine[]) {
  for (const line of lines) {
    const qty = Math.max(1, Number(line.quantity) || 1);
    const variant = await resolveVariant(line);
    if (!variant) continue;
    const product = await (prisma as any).product.findUnique({
      where: { id: variant.productId },
      select: { trackInventory: true, fulfillmentMode: true }
    });
    const tracks =
      String(product?.fulfillmentMode || '').toUpperCase() !== 'DROPSHIP' &&
      product?.trackInventory !== false;
    if (!tracks) continue;
    await prisma.$executeRaw`
      UPDATE product_variants
      SET stock = GREATEST(0, stock - ${qty})
      WHERE id = ${variant.id}
    `;
  }
}

/** Finalize: remove reservation and deduct from ProductVariant.stock. */
export async function finalizeStock(lines: ReserveLine[]) {
  for (const line of lines) {
    const qty = Math.max(1, Number(line.quantity) || 1);
    const variant = await resolveVariant(line);
    if (!variant) continue;
    const product = await (prisma as any).product.findUnique({
      where: { id: variant.productId },
      select: { trackInventory: true, fulfillmentMode: true }
    });
    const tracks =
      String(product?.fulfillmentMode || '').toUpperCase() !== 'DROPSHIP' &&
      product?.trackInventory !== false;
    if (!tracks) {
      // Still clear any leftover reservation from older Mode A listings.
      await prisma.$executeRaw`
        UPDATE product_variants
        SET "stockReserved" = GREATEST(0, "stockReserved" - ${qty})
        WHERE id = ${variant.id}
      `;
      continue;
    }
    await prisma.$executeRaw`
      UPDATE product_variants
      SET
        stock = GREATEST(0, stock - ${qty}),
        "stockReserved" = GREATEST(0, "stockReserved" - ${qty})
      WHERE id = ${variant.id}
    `;
  }
}
