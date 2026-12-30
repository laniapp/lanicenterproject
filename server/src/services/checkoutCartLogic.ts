/** Pure helpers for claiming a buyer cart during checkout. */

export type ClaimedCartItem = {
  id: string;
  buyerId: string;
  productId: string;
  variantId: string;
  quantity: number;
};

export function checkoutCartLockKey(buyerId: string): string {
  return `checkout:${String(buyerId || '').trim()}`;
}

export function canRestoreCartItem(item: ClaimedCartItem): boolean {
  return Boolean(
    String(item.buyerId || '').trim() &&
      String(item.productId || '').trim() &&
      String(item.variantId || '').trim()
  );
}

export function restoredCartQuantity(quantity: number): number {
  return Math.max(1, Number(quantity) || 1);
}
