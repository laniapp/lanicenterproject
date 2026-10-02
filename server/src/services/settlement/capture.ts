import { prisma } from '../../db.js';
import { calculateSettlement } from './calculate.js';

export type CaptureOpts = {
  orderId: string;
  sellerId: string;
  grossIqd: number;
  paymentMethod: string;
  /** ONLINE | COD */
  captureKind?: 'ONLINE' | 'COD';
};

/**
 * Capture buyer payment into platform escrow. Does NOT credit seller.
 * Idempotent via OrderSettlement.orderId unique + ledger idempotencyKey.
 */
export async function captureOrderPayment(opts: CaptureOpts) {
  const sellerId = String(opts.sellerId || '').trim();
  const orderId = String(opts.orderId || '').trim();
  if (!sellerId || !orderId) return { ok: false as const, reason: 'missing_ids' };

  const existing = await (prisma as any).orderSettlement.findUnique({
    where: { orderId }
  });
  if (existing) return { ok: true as const, already: true, settlement: existing };

  const seller = await prisma.seller.findUnique({
    where: { id: sellerId },
    select: {
      platformFeePercent: true,
      settlementMode: true,
      settlementDelayDays: true
    } as any
  });

  const feePercent = Number((seller as any)?.platformFeePercent ?? 8);
  const amounts = calculateSettlement(opts.grossIqd, feePercent);
  const mode = String((seller as any)?.settlementMode || 'ON_DELIVERED').toUpperCase();
  const delayDays = Math.max(0, Number((seller as any)?.settlementDelayDays || 0));
  const now = new Date();
  const kind = opts.captureKind || 'ONLINE';

  // For ON_DELIVERED / BOTH we wait for delivered (releasableAt set later).
  // For SCHEDULED-only, leave releasableAt null until cron qualifies.
  let status = 'HELD';
  let releasableAt: Date | null = null;
  if (mode === 'SCHEDULED' && kind === 'ONLINE') {
    // Online SCHEDULED: releasable after delay from capture (cron will release).
    releasableAt = new Date(now.getTime() + delayDays * 86400000);
    if (delayDays === 0) status = 'RELEASABLE';
  }

  const settlement = await (prisma as any).orderSettlement.create({
    data: {
      orderId,
      sellerId,
      grossIqd: amounts.grossIqd,
      feePercentSnapshot: amounts.feePercent,
      feeIqd: amounts.feeIqd,
      netSellerIqd: amounts.netSellerIqd,
      paymentMethod: opts.paymentMethod,
      status,
      capturedAt: now,
      releasableAt
    }
  });

  const entryType = kind === 'COD' ? 'COD_CAPTURED' : 'PAYMENT_CAPTURED';
  try {
    await (prisma as any).platformLedgerEntry.create({
      data: {
        accountType: 'PLATFORM_ESCROW',
        entryType,
        sellerId,
        orderId,
        paymentMethod: opts.paymentMethod,
        grossIqd: amounts.grossIqd,
        feeIqd: amounts.feeIqd,
        netIqd: amounts.netSellerIqd,
        idempotencyKey: `order:${orderId}:capture`
      }
    });
  } catch (err: any) {
    if (!String(err?.code || '').includes('P2002')) throw err;
  }

  return { ok: true as const, already: false, settlement };
}

/**
 * Mark settlement releasable after DELIVERED (+ delay).
 * For ON_DELIVERED / BOTH: may release immediately if delay=0.
 */
export async function markSettlementReleasableOnDelivered(orderId: string) {
  const settlement = await (prisma as any).orderSettlement.findUnique({
    where: { orderId }
  });
  if (!settlement) return { ok: false as const, reason: 'no_settlement' };
  if (settlement.status === 'RELEASED' || settlement.status === 'REFUNDED' || settlement.status === 'CANCELLED') {
    return { ok: true as const, skipped: true };
  }

  const seller = await prisma.seller.findUnique({
    where: { id: settlement.sellerId },
    select: { settlementMode: true, settlementDelayDays: true } as any
  });
  const mode = String((seller as any)?.settlementMode || 'ON_DELIVERED').toUpperCase();
  if (mode === 'SCHEDULED') {
    // Delivered does not force release in SCHEDULED-only mode (cron handles).
    return { ok: true as const, skipped: true, reason: 'scheduled_only' };
  }

  const delayDays = Math.max(0, Number((seller as any)?.settlementDelayDays || 0));
  const releasableAt = new Date(Date.now() + delayDays * 86400000);
  const nextStatus = delayDays === 0 ? 'RELEASABLE' : 'HELD';

  await (prisma as any).orderSettlement.update({
    where: { orderId },
    data: { status: nextStatus, releasableAt }
  });

  if (delayDays === 0) {
    const { releaseSettlement } = await import('./release.js');
    return releaseSettlement(orderId);
  }
  return { ok: true as const, releasableAt };
}
