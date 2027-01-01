import { codStockHeld } from './stockMeta.js';

export type ReserveLine = {
  productId: string;
  quantity: number;
  variantId?: string | null;
};

export type StockCloseAction = 'restock' | 'release' | 'none';

function timelineHasStatus(meta: unknown, status: string): boolean {
  if (!meta || typeof meta !== 'object') return false;
  const timeline = (meta as { timeline?: unknown }).timeline;
  if (!Array.isArray(timeline)) return false;
  const want = status.toUpperCase();
  return timeline.some((event) => {
    if (!event || typeof event !== 'object') return false;
    return String((event as { status?: unknown }).status || '').toUpperCase() === want;
  });
}

function stockAlreadyClosed(meta: unknown): boolean {
  if (!meta || typeof meta !== 'object') return false;
  return Boolean(String((meta as { stockClosedAt?: unknown }).stockClosedAt || '').trim());
}

/** True after COD delivery deducted on-hand stock. */
export function codWasDelivered(order: {
  status?: string | null;
  paymentStatus?: string | null;
  paymentMeta?: unknown;
}): boolean {
  if (String(order.status || '').toUpperCase() === 'DELIVERED') return true;
  if (String(order.paymentStatus || '').toUpperCase() === 'PAID') return true;
  return timelineHasStatus(order.paymentMeta, 'DELIVERED');
}

/**
 * Paid online/wallet orders already deducted on-hand stock.
 * Unpaid online holds only raised stockReserved.
 * COD checkout holds stock until delivery finalizes it, or until fail/cancel
 * releases the hold. A delivered COD return must put the sold units back.
 */
export function stockCloseAction(order: {
  paymentStatus?: string | null;
  paymentMethod?: string | null;
  status?: string | null;
  paymentMeta?: unknown;
}): StockCloseAction {
  const pay = String(order.paymentStatus || '').toUpperCase();
  const method = String(order.paymentMethod || '').toUpperCase();
  if (method === '') return 'none';
  if (method === 'COD') {
    if (stockAlreadyClosed(order.paymentMeta)) return 'none';
    const st = String(order.status || '').toUpperCase();
    if (st !== 'FAILED' && st !== 'RETURNED' && st !== 'CANCELLED') return 'none';
    if (codWasDelivered(order)) return 'restock';
    if (codStockHeld(order.paymentMeta)) return 'release';
    return 'none';
  }
  if (pay === 'PAID') return 'restock';
  if (
    pay === 'PENDING' &&
    (method === 'FIB' ||
      method === 'FASTPAY' ||
      method === 'ZAIN' ||
      method === 'QI' ||
      method === 'ASIAPAY' ||
      method === 'WALLET')
  ) {
    return 'release';
  }
  return 'none';
}

export function linesFromOrder(order: {
  lines?: Array<{ productId?: string | null; quantity?: number | null; variantId?: string | null }> | null;
  paymentMeta?: any;
}): ReserveLine[] {
  const rows = Array.isArray(order.lines) && order.lines.length
    ? order.lines
    : Array.isArray(order.paymentMeta?.lines)
      ? order.paymentMeta.lines
      : [];
  return rows
    .map((l: any) => ({
      productId: String(l.productId || ''),
      quantity: Math.max(1, Number(l.quantity) || 1),
      variantId: l.variantId ? String(l.variantId) : null
    }))
    .filter((l: ReserveLine) => l.productId);
}
