import { prisma } from '../../db.js';

/**
 * Release HELD/RELEASABLE settlement: fee → platform revenue, net → seller payable + earnings ledger.
 * Idempotent via ledger keys + conditional status transition in one transaction.
 */
export async function releaseSettlement(orderId: string) {
  const settlement = await (prisma as any).orderSettlement.findUnique({
    where: { orderId }
  });
  if (!settlement) return { ok: false as const, reason: 'no_settlement' };
  if (settlement.status === 'RELEASED') return { ok: true as const, already: true };
  if (settlement.status === 'REFUNDED' || settlement.status === 'CANCELLED') {
    return { ok: false as const, reason: `status_${settlement.status}` };
  }

  const now = new Date();
  const sellerId = settlement.sellerId;
  const gross = Number(settlement.grossIqd);
  const feeIqd = Number(settlement.feeIqd);
  const net = Number(settlement.netSellerIqd);
  const method = String(settlement.paymentMethod || 'unknown');

  try {
    await prisma.$transaction(async (tx: any) => {
      const claimed = await tx.orderSettlement.updateMany({
        where: {
          orderId,
          status: { in: ['HELD', 'RELEASABLE'] }
        },
        data: { status: 'RELEASED', releasedAt: now }
      });
      if (!claimed?.count) {
        const cur = await tx.orderSettlement.findUnique({ where: { orderId } });
        if (cur?.status === 'RELEASED') return;
        throw Object.assign(new Error(`status_${cur?.status || 'unknown'}`), { code: 'SETTLEMENT_STATUS' });
      }

      try {
        await tx.platformLedgerEntry.create({
          data: {
            accountType: 'PLATFORM_REVENUE',
            entryType: 'FEE_RETAINED',
            sellerId,
            orderId,
            paymentMethod: method,
            grossIqd: gross,
            feeIqd,
            netIqd: feeIqd,
            idempotencyKey: `order:${orderId}:fee`
          }
        });
      } catch (err: any) {
        if (!String(err?.code || '').includes('P2002')) throw err;
      }

      try {
        await tx.platformLedgerEntry.create({
          data: {
            accountType: 'SELLER_PAYABLE',
            entryType: 'SETTLEMENT_RELEASE',
            sellerId,
            orderId,
            paymentMethod: method,
            grossIqd: gross,
            feeIqd,
            netIqd: net,
            idempotencyKey: `order:${orderId}:release`
          }
        });
      } catch (err: any) {
        if (!String(err?.code || '').includes('P2002')) throw err;
      }

      // Prefer idempotent wallet credit when a unique constraint exists; otherwise create once in this txn.
      const existingWallet = await tx.walletLedgerEntry.findFirst({
        where: {
          sellerId,
          orderId,
          provider: 'settlement',
          direction: 'credit'
        },
        select: { id: true }
      });
      if (!existingWallet && net > 0) {
        await tx.walletLedgerEntry.create({
          data: {
            sellerId,
            provider: 'settlement',
            direction: 'credit',
            amountIqd: net,
            orderId,
            note: `Settlement release (fee ${Number(settlement.feePercentSnapshot)}%)`
          }
        });
      }
    });
  } catch (err: any) {
    if (err?.code === 'SETTLEMENT_STATUS') {
      return { ok: false as const, reason: String(err.message || 'status_unknown') };
    }
    throw err;
  }

  // Auto-enqueue payout if above min (Staff marks paid later).
  try {
    const seller = await prisma.seller.findUnique({
      where: { id: sellerId },
      select: { payoutMinIqd: true } as any
    });
    const min = Math.max(0, Number((seller as any)?.payoutMinIqd || 0));
    if (net >= min && min >= 0) {
      const pending = await (prisma as any).payoutRequest.findFirst({
        where: { sellerId, status: 'PENDING', staffNote: `auto:${orderId}` }
      });
      if (!pending && net > 0) {
        await (prisma as any).payoutRequest.create({
          data: {
            sellerId,
            amountIqd: net,
            provider: 'manual',
            status: 'PENDING',
            createdBy: 'SYSTEM',
            staffNote: `auto:${orderId}`
          }
        });
      }
    }
  } catch {
    /* optional */
  }

  return { ok: true as const, already: false, netIqd: net, feeIqd };
}

export async function cancelOrRefundSettlement(orderId: string, reason: 'CANCELLED' | 'REFUNDED') {
  const settlement = await (prisma as any).orderSettlement.findUnique({
    where: { orderId }
  });
  if (!settlement) return { ok: false as const, reason: 'no_settlement' };
  if (settlement.status === 'RELEASED') {
    // Already released — Staff must handle clawback manually for now.
    return { ok: false as const, reason: 'already_released' };
  }
  if (settlement.status === 'REFUNDED' || settlement.status === 'CANCELLED') {
    return { ok: true as const, already: true };
  }

  const claimed = await (prisma as any).orderSettlement.updateMany({
    where: { orderId, status: { in: ['HELD', 'RELEASABLE'] } },
    data: { status: reason }
  });
  if (!claimed?.count) {
    const cur = await (prisma as any).orderSettlement.findUnique({ where: { orderId } });
    if (cur?.status === reason) return { ok: true as const, already: true };
    return { ok: false as const, reason: `status_${cur?.status || 'unknown'}` };
  }

  try {
    await (prisma as any).platformLedgerEntry.create({
      data: {
        accountType: 'PLATFORM_ESCROW',
        entryType: 'REFUND',
        sellerId: settlement.sellerId,
        orderId,
        paymentMethod: settlement.paymentMethod,
        grossIqd: Number(settlement.grossIqd),
        feeIqd: Number(settlement.feeIqd),
        netIqd: Number(settlement.netSellerIqd),
        idempotencyKey: `order:${orderId}:${reason.toLowerCase()}`
      }
    });
  } catch (err: any) {
    if (!String(err?.code || '').includes('P2002')) throw err;
  }
  return { ok: true as const };
}
