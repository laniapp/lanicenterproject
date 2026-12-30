/**
 * Online checkout reserves stock until reservedUntil. That release used to run
 * only when the buyer polled payment status. Closing the app left stockReserved
 * in place, so the SKU stayed unsellable.
 */
import { prisma } from '../../db.js';
import { confirmViaProvider } from '../../modules/paymentWebhookController.js';
import { markOrderFailedOrExpired } from './markPaid.js';
import { releaseExpiredPaymentHolds } from './holdRelease.js';

const ONLINE_METHODS = ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY'] as const;

export async function sweepExpiredPaymentHolds(): Promise<number> {
  return releaseExpiredPaymentHolds({
    list: () =>
      (prisma as any).order.findMany({
        where: {
          paymentStatus: 'PENDING',
          reservedUntil: { lt: new Date() },
          paymentMethod: { in: [...ONLINE_METHODS] }
        },
        orderBy: { reservedUntil: 'asc' },
        take: 25
      }),
    inquire: (order) => confirmViaProvider(order, { persistFailure: true }),
    expire: (orderId) => markOrderFailedOrExpired(orderId, 'EXPIRED').then(() => undefined)
  });
}
