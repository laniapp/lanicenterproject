// File: server/src/services/payments/markPaid.ts
import { prisma } from '../../db.js';
import { amountsMatchIqd, toIntegerIqd } from './iqd.js';
import { deductOnHand, finalizeStock, releaseStock, type ReserveLine } from './stock.js';
import { holdAlreadyReleased, PAID_CLAIM_STATUSES, providerPaymentApplies } from './paymentApply.js';
import type { PaymentMethodId } from './types.js';
import { appendTimeline } from '../orderTracking.js';
import { resolvePaidClaim } from './paymentClaim.js';

const balanceSettingKey: Record<Exclude<PaymentMethodId, 'COD'>, string> = {
  FIB: 'walletFibBalance',
  FASTPAY: 'walletFastPayBalance',
  ZAIN: 'walletZainBalance',
  QI: 'walletQiBalance',
  ASIAPAY: 'walletAsiaPayBalance'
};

function linesFromMeta(meta: any): ReserveLine[] {
  const lines = meta?.lines;
  if (!Array.isArray(lines)) return [];
  return lines
    .map((l: any) => ({
      productId: String(l.productId || ''),
      quantity: Math.max(1, Number(l.quantity) || 1),
      variantId: l.variantId ? String(l.variantId) : null
    }))
    .filter((l: ReserveLine) => l.productId);
}

async function creditLedger(
  sellerId: string | null | undefined,
  method: Exclude<PaymentMethodId, 'COD'>,
  amountIqd: number,
  orderId?: string
) {
  const amount = toIntegerIqd(amountIqd);
  if (amount <= 0) return;
  // Tenant-only balances — never credit a shared global FinancialLedger row.
  if (!sellerId) return;

  // Source of truth: WalletLedgerEntry (credit). Keep settings wallet*Balance in sync
  // for one release while any UI still reads those keys (dashboard currently zeros them).
  try {
    await (prisma as any).walletLedgerEntry.create({
      data: {
        sellerId,
        provider: method,
        direction: 'credit',
        amountIqd: amount,
        orderId: orderId || null,
        note: `order payment ${method}`
      }
    });
  } catch (err: any) {
    console.warn('[markPaid] wallet ledger write failed', err?.message || err);
  }

  const key = `seller:${sellerId}:${balanceSettingKey[method]}`;
  const existing = await prisma.setting.findUnique({ where: { key } });
  const prev = existing ? Number(existing.value || 0) : 0;
  const next = (Number.isFinite(prev) ? prev : 0) + amount;
  await prisma.setting.upsert({
    where: { key },
    create: { key, value: String(next) },
    update: { value: String(next) }
  });
}

/**
 * Idempotent: only one transition to PAID.
 * Never trust the client — call only after provider confirmation.
 * CANCELLED online orders are included so a payment that completes after
 * the buyer cancels is still fulfilled instead of leaving the capture stuck.
 */
export async function markOrderPaid(orderId: string, confirmedAmountIqd?: number) {
  const order = await (prisma as any).order.findUnique({ where: { id: orderId } });
  if (!order) return { ok: false as const, reason: 'not_found' };
  if (order.paymentStatus === 'PAID') return { ok: true as const, already: true };
  if (order.paymentMethod === 'COD') {
    return { ok: false as const, reason: 'cod_order' };
  }
  if (!providerPaymentApplies(String(order.paymentMethod || ''), String(order.paymentStatus || ''))) {
    return { ok: false as const, reason: `status_${order.paymentStatus}` };
  }
  const releasedHold = holdAlreadyReleased(String(order.paymentStatus || ''));

  const expected = toIntegerIqd(order.codAmountIqd);
  if (confirmedAmountIqd != null && !amountsMatchIqd(confirmedAmountIqd, expected)) {
    return { ok: false as const, reason: 'amount_mismatch' };
  }

  const meta = (order.paymentMeta as any) || {};
  const lines = linesFromMeta(meta);

  // Conditional write: a concurrent poll and webhook both see PENDING, then
  // both hear PAID from the provider. Only one update matches.
  const claimed = await (prisma as any).order.updateMany({
    where: {
      id: orderId,
      paymentMethod: { not: 'COD' },
      paymentStatus: { in: [...PAID_CLAIM_STATUSES] }
    },
    data: {
      paymentStatus: 'PAID',
      status: 'PROCESSING',
      paymentMeta: appendTimeline(
        {
          ...meta,
          paidAt: new Date().toISOString()
        },
        'PROCESSING',
        { by: 'payment', note: 'Payment confirmed' }
      )
    }
  });
  const claim = resolvePaidClaim(
    claimed?.count,
    Number(claimed?.count) === 1
      ? 'PAID'
      : (
          await (prisma as any).order.findUnique({
            where: { id: orderId },
            select: { paymentStatus: true }
          })
        )?.paymentStatus
  );
  if (!claim.ok) return { ok: false as const, reason: claim.reason };
  if (claim.already) return { ok: true as const, already: true };

  if (lines.length) {
    if (releasedHold) await deductOnHand(lines);
    else await finalizeStock(lines);
  }

  await creditLedger(
    order.sellerId,
    order.paymentMethod as Exclude<PaymentMethodId, 'COD'>,
    expected,
    orderId
  );

  // Burn coupon only after confirmed payment (online wallets).
  const couponId = String(meta?.coupon?.id || '').trim();
  if (couponId) {
    try {
      const { incrementCouponUse } = await import('../couponService.js');
      await incrementCouponUse(couponId);
    } catch {
      /* best effort — payment already confirmed */
    }
  }

  // Clear buyer cart after successful pay
  if (order.buyerId) {
    await (prisma as any).cartItem.deleteMany({ where: { buyerId: order.buyerId } });
  }

  try {
    const { notifyBuyerOrderUpdate } = await import('../buyerPush.js');
    void notifyBuyerOrderUpdate({
      buyerId: order.buyerId,
      orderId,
      status: 'PAID'
    });
  } catch {
    /* push optional */
  }

  try {
    const { enqueueDropshipJobsForOrder } = await import('../dropship/fulfillment.js');
    void enqueueDropshipJobsForOrder(orderId).catch((err) =>
      console.warn('[markPaid] dropship enqueue failed', err?.message || err)
    );
  } catch {
    /* dropship optional */
  }

  return { ok: true as const, already: false };
}

export async function markOrderFailedOrExpired(
  orderId: string,
  next: 'FAILED' | 'EXPIRED'
) {
  const order = await (prisma as any).order.findUnique({ where: { id: orderId } });
  if (!order) return;
  if (order.paymentStatus === 'PAID') return;
  if (order.paymentStatus !== 'PENDING') return;

  const meta = (order.paymentMeta as any) || {};
  const lines = linesFromMeta(meta);

  // Claim PENDING first so a poll and the expiry sweep cannot both subtract the same reservation.
  const claimed = await (prisma as any).order.updateMany({
    where: { id: orderId, paymentStatus: 'PENDING' },
    data: {
      paymentStatus: next,
      status: 'FAILED',
      paymentMeta: appendTimeline(
        { ...meta, closedAt: new Date().toISOString(), closeReason: next },
        'FAILED',
        { by: 'payment', note: next }
      )
    }
  });
  // Release only after this call owns the row, so a paid confirm cannot
  // have its stock put back or its PAID status overwritten.
  if (!claimed?.count) return;

  if (lines.length) await releaseStock(lines);
}
