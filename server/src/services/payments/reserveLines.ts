/** Soft-reserve / finalize lines keyed by SKU when possible. */
export type ReserveLine = {
  productId: string;
  quantity: number;
  variantId?: string | null;
};

/**
 * Lines stored on an order for a later release. Keeps variantId so cancel
 * returns the reservation to the SKU that was reserved, not the first variant.
 */
export function reserveLinesFromPaymentMeta(meta: unknown): ReserveLine[] {
  const bag =
    meta && typeof meta === 'object'
      ? (meta as { items?: unknown; lines?: unknown })
      : {};
  const items = Array.isArray(bag.items) && bag.items.length > 0 ? bag.items : null;
  const lines = items ?? (Array.isArray(bag.lines) ? bag.lines : []);
  return lines
    .map((line) => {
      const row =
        line && typeof line === 'object' ? (line as Record<string, unknown>) : {};
      const variantRaw = row.variantId;
      const variantId =
        typeof variantRaw === 'string' && variantRaw.trim() ? variantRaw.trim() : null;
      return {
        productId: String(row.productId || ''),
        quantity: Math.max(1, Number(row.quantity) || 1),
        variantId
      };
    })
    .filter((line) => line.productId);
}
