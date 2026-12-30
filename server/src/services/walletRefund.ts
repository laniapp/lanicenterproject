import { toIntegerIqd } from './payments/iqd.js';

export type WalletRefundOrder = {
  id: string;
  buyerId?: string | null;
  sellerId?: string | null;
  paymentMethod?: string | null;
  paymentStatus?: string | null;
  codAmountIqd?: unknown;
};

/** Amount to put back when a paid wallet order is failed, returned, or deleted. */
export function paidWalletRefundDue(order: WalletRefundOrder): number {
  if (String(order.paymentMethod || '').toUpperCase() !== 'WALLET') return 0;
  if (String(order.paymentStatus || '').toUpperCase() !== 'PAID') return 0;
  if (!String(order.buyerId || '').trim() || !String(order.sellerId || '').trim()) return 0;
  return toIntegerIqd(order.codAmountIqd);
}
