export type ReserveLine = {
  productId: string;
  quantity: number;
  variantId?: string | null;
};

export type StockCloseAction = 'restock' | 'release' | 'none';

/**
 * Paid online/wallet orders already deducted on-hand stock.
 * Unpaid online holds only raised stockReserved.
 * COD on this tree does neither, so closing it must not invent units.
 */
export function stockCloseAction(order: {
  paymentStatus?: string | null;
  paymentMethod?: string | null;
}): StockCloseAction {
  const pay = String(order.paymentStatus || '').toUpperCase();
  const method = String(order.paymentMethod || '').toUpperCase();
  if (method === 'COD' || method === '') return 'none';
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
