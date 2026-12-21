type ReserveLine = {
  productId: string;
  quantity: number;
  variantId?: string | null;
};

/** Lines stored on `order.paymentMeta` at checkout, including the purchased SKU. */
export function stockLinesFromMeta(meta: unknown): ReserveLine[] {
  const bag = meta && typeof meta === 'object' ? (meta as { lines?: unknown; items?: unknown }) : null;
  const raw = Array.isArray(bag?.lines) ? bag.lines : Array.isArray(bag?.items) ? bag.items : [];
  return raw
    .map((line) => {
      const row =
        line && typeof line === 'object'
          ? (line as { productId?: unknown; quantity?: unknown; variantId?: unknown })
          : {};
      return {
        productId: String(row.productId || ''),
        quantity: Math.max(1, Number(row.quantity) || 1),
        variantId: row.variantId ? String(row.variantId) : null
      };
    })
    .filter((line) => line.productId);
}

/** True when checkout reserved stock for a cash-on-delivery order. */
export function codStockHeld(meta: unknown): boolean {
  return Boolean(meta && typeof meta === 'object' && (meta as { codStockHeld?: unknown }).codStockHeld);
}
