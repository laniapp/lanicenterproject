// File: server/src/services/payments/orderDelete.ts
import type { ReserveLine } from './stock.js';
import { codStockHeld } from './stockMeta.js';
import { codWasDelivered } from './stockClose.js';

function holdsReservedStock(method: string): boolean {
  return (
    method === 'WALLET' ||
    method === 'FIB' ||
    method === 'FASTPAY' ||
    method === 'ZAIN' ||
    method === 'QI' ||
    method === 'ASIAPAY'
  );
}

export type OrderDeleteDecision =
  | { action: 'refuse'; reason: 'paid' | 'settlement' }
  | { action: 'delete'; release: ReserveLine[] };

type DeleteLine = {
  productId?: string | null;
  quantity?: number | null;
  variantId?: string | null;
  isDropship?: boolean | null;
};

/** Lines checkout stored on the order. Meta keeps the dropship flag; table rows do not. */
export function linesForOrderDelete(order: {
  lines?: Array<{
    productId?: string | null;
    quantity?: number | null;
    variantId?: string | null;
  }> | null;
  paymentMeta?: unknown;
}): DeleteLine[] {
  const meta =
    order.paymentMeta && typeof order.paymentMeta === 'object'
      ? (order.paymentMeta as { lines?: unknown }).lines
      : null;
  if (Array.isArray(meta) && meta.length) {
    return meta.map((line) => {
      const row = line && typeof line === 'object' ? (line as DeleteLine) : {};
      return {
        productId: row.productId,
        quantity: row.quantity,
        variantId: row.variantId,
        isDropship: Boolean(row.isDropship)
      };
    });
  }
  return (order.lines || []).map((line) => ({
    productId: line.productId,
    quantity: line.quantity,
    variantId: line.variantId,
    isDropship: false
  }));
}

/**
 * Hard-delete must not drop a paid order or an escrow row, and must not leave
 * a pending card/wallet hold in stockReserved.
 */
export function decideOrderDelete(order: {
  paymentStatus?: string | null;
  paymentMethod?: string | null;
  status?: string | null;
  paymentMeta?: unknown;
  hasSettlement: boolean;
  lines: DeleteLine[];
}): OrderDeleteDecision {
  const paymentStatus = String(order.paymentStatus || '').toUpperCase();
  if (paymentStatus === 'PAID') return { action: 'refuse', reason: 'paid' };
  if (order.hasSettlement) return { action: 'refuse', reason: 'settlement' };

  const method = String(order.paymentMethod || '').toUpperCase();
  const closedAt =
    order.paymentMeta && typeof order.paymentMeta === 'object'
      ? String((order.paymentMeta as { stockClosedAt?: unknown }).stockClosedAt || '').trim()
      : '';
  const holdsCodStock =
    method === 'COD' &&
    !closedAt &&
    !codWasDelivered(order) &&
    codStockHeld(order.paymentMeta);
  const holdsStock = (paymentStatus === 'PENDING' && holdsReservedStock(method)) || holdsCodStock;
  if (!holdsStock) return { action: 'delete', release: [] };

  const release: ReserveLine[] = [];
  for (const line of order.lines) {
    if (line.isDropship) continue;
    const productId = String(line.productId || '').trim();
    if (!productId) continue;
    const variantId = String(line.variantId || '').trim();
    release.push({
      productId,
      quantity: Math.max(1, Number(line.quantity) || 1),
      variantId: variantId || null
    });
  }
  return { action: 'delete', release };
}
