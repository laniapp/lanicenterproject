/**
 * Serialize buyer checkout by claiming cart rows under a per-buyer lock.
 * A second overlapping submit then sees an empty cart instead of placing a duplicate order.
 */
import { prisma } from '../db.js';
import {
  canRestoreCartItem,
  checkoutCartLockKey,
  restoredCartQuantity,
  type ClaimedCartItem
} from './checkoutCartLogic.js';

export type { ClaimedCartItem };

export async function claimBuyerCart(buyerId: string): Promise<ClaimedCartItem[]> {
  const id = String(buyerId || '').trim();
  if (!id) return [];
  return prisma.$transaction(async (tx) => {
    await tx.$executeRawUnsafe(
      `SELECT pg_advisory_xact_lock(hashtext($1)::bigint)`,
      checkoutCartLockKey(id)
    );
    const items = await tx.cartItem.findMany({ where: { buyerId: id } });
    if (items.length) {
      await tx.cartItem.deleteMany({ where: { buyerId: id } });
    }
    return items.map((item) => ({
      id: item.id,
      buyerId: item.buyerId,
      productId: item.productId,
      variantId: item.variantId,
      quantity: item.quantity
    }));
  });
}

/** Put claimed rows back after a failed checkout. Existing lines win so a concurrent add is kept. */
export async function restoreBuyerCart(items: ClaimedCartItem[]): Promise<void> {
  for (const item of items) {
    if (!canRestoreCartItem(item)) continue;
    const buyerId = String(item.buyerId).trim();
    const productId = String(item.productId).trim();
    const variantId = String(item.variantId).trim();
    const quantity = restoredCartQuantity(item.quantity);
    try {
      await prisma.cartItem.upsert({
        where: {
          buyerId_productId_variantId: { buyerId, productId, variantId }
        },
        create: { buyerId, productId, variantId, quantity },
        update: {}
      });
    } catch {
      /* product or variant may already be gone */
    }
  }
}
