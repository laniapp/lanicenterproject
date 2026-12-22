import type { ReserveLine } from './stock.js';

const ONLINE_METHODS = new Set(['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY']);

/** Lines stored on checkout meta, including the SKU that was reserved. */
export function holdLinesFromMeta(meta: unknown): ReserveLine[] {
  const raw = meta && typeof meta === 'object' ? (meta as { lines?: unknown; items?: unknown }) : {};
  const rows = Array.isArray(raw.lines) && raw.lines.length
    ? raw.lines
    : Array.isArray(raw.items)
      ? raw.items
      : [];
  return rows
    .map((row: any) => ({
      productId: String(row?.productId || ''),
      quantity: Math.max(1, Number(row?.quantity) || 1),
      variantId: row?.variantId ? String(row.variantId) : null
    }))
    .filter((line) => line.productId);
}

/** Online checkout still holding reserved units. */
export function unpaidOnlineHold(order: {
  paymentMethod?: string | null;
  paymentStatus?: string | null;
} | null | undefined): boolean {
  if (!order) return false;
  return (
    ONLINE_METHODS.has(String(order.paymentMethod || '').toUpperCase()) &&
    String(order.paymentStatus || '').toUpperCase() === 'PENDING'
  );
}
