// File: server/src/services/payments/stock.ts
import { prisma } from '../../db.js';
import { linesFromOrder, stockCloseAction, type ReserveLine } from './stockClose.js';

export { linesFromOrder, stockCloseAction } from './stockClose.js';
export type { ReserveLine, StockCloseAction } from './stockClose.js';
export { reserveLinesFromPaymentMeta } from './reserveLines.js';

/** Soft-reserve / finalize lines keyed by SKU when possible. */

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

/** Deduct on-hand stock for a sale that never took a reservation. */
export const deductOnHandStock = deductOnHand;

/** Put sold units back on the purchased SKU after a paid fail or return. */
export async function restockSold(lines: ReserveLine[]) {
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
      SET stock = stock + ${qty}
      WHERE id = ${variant.id}
    `;
  }
}

async function claimStockClosed(orderId: string) {
  const claimed = await prisma.$executeRaw`
    UPDATE orders
    SET "paymentMeta" = jsonb_set(
      COALESCE("paymentMeta", '{}'::jsonb),
      '{stockClosedAt}',
      to_jsonb(${new Date().toISOString()}::text),
      true
    )
    WHERE id = ${orderId}
      AND COALESCE("paymentMeta"->>'stockClosedAt', '') = ''
  `;
  return Boolean(claimed && Number(claimed) >= 1);
}

/**
 * Close inventory for a failed, cancelled, or returned order once.
 * Paid: restock on-hand. Unpaid online: claim PENDING then release the hold.
 * COD: release an undelivered hold, or restock after a delivered return.
 */
export async function applyOrderStockClose(orderId: string) {
  const order = await (prisma as any).order.findUnique({
    where: { id: orderId },
    include: { lines: true }
  });
  if (!order) return { ok: false as const, reason: 'not_found' };
  const action = stockCloseAction(order);
  if (action === 'none') return { ok: true as const, action };
  const lines = linesFromOrder(order);
  if (!lines.length) return { ok: true as const, action: 'none' as const };

  if (action === 'release') {
    if (String(order.paymentMethod || '').toUpperCase() === 'COD') {
      if (!(await claimStockClosed(orderId))) return { ok: true as const, action, already: true };
      await releaseStock(lines);
      return { ok: true as const, action };
    }
    const claimed = await (prisma as any).order.updateMany({
      where: { id: orderId, paymentStatus: 'PENDING' },
      data: { paymentStatus: 'FAILED', reservedUntil: null }
    });
    if (!claimed?.count) return { ok: true as const, action, already: true };
    await releaseStock(lines);
    return { ok: true as const, action };
  }

  if (!(await claimStockClosed(orderId))) return { ok: true as const, action, already: true };
  await restockSold(lines);
  return { ok: true as const, action };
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
