import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { claimPayoutPaid } from '../services/payoutPaidClaim.js';
import { releaseSettlement } from '../services/settlement/release.js';
import {
  requirePlatformOwner,
  requirePlatformPermission,
  writePlatformAudit
} from './platformShared.js';

const mapSettlement = (s: any) => ({
  id: s.id,
  orderId: s.orderId,
  sellerId: s.sellerId,
  sellerName: s.seller?.name || null,
  status: s.status,
  grossIqd: Number(s.grossIqd),
  feePercentSnapshot: Number(s.feePercentSnapshot),
  feeIqd: Number(s.feeIqd),
  netSellerIqd: Number(s.netSellerIqd),
  paymentMethod: s.paymentMethod || '',
  capturedAt: s.capturedAt,
  releasableAt: s.releasableAt,
  releasedAt: s.releasedAt,
  createdAt: s.createdAt,
  updatedAt: s.updatedAt
});

const mapPayout = (p: any) => ({
  id: p.id,
  sellerId: p.sellerId,
  sellerName: p.seller?.name || null,
  amountIqd: Number(p.amountIqd),
  provider: p.provider,
  status: p.status,
  staffNote: p.staffNote,
  createdBy: p.createdBy,
  externalRef: p.externalRef,
  paidAt: p.paidAt,
  createdAt: p.createdAt,
  updatedAt: p.updatedAt
});

async function orgFinanceTotals(sellerId: string) {
  const [held, released, feeAgg, paidOut, payable] = await Promise.all([
    (prisma as any).orderSettlement.aggregate({
      where: { sellerId, status: { in: ['HELD', 'RELEASABLE'] } },
      _sum: { grossIqd: true, netSellerIqd: true },
      _count: { _all: true }
    }),
    (prisma as any).orderSettlement.aggregate({
      where: { sellerId, status: 'RELEASED' },
      _sum: { netSellerIqd: true },
      _count: { _all: true }
    }),
    (prisma as any).platformLedgerEntry.aggregate({
      where: { sellerId, accountType: 'PLATFORM_REVENUE', entryType: 'FEE_RETAINED' },
      _sum: { netIqd: true }
    }),
    (prisma as any).payoutRequest.aggregate({
      where: { sellerId, status: 'PAID' },
      _sum: { amountIqd: true }
    }),
    (prisma as any).walletLedgerEntry.findMany({
      where: { sellerId },
      select: { direction: true, amountIqd: true }
    })
  ]);

  let credits = 0;
  let debits = 0;
  for (const row of payable) {
    const amt = Number(row.amountIqd || 0);
    if (row.direction === 'credit') credits += amt;
    else debits += amt;
  }

  return {
    heldCount: held._count?._all || 0,
    heldGrossIqd: Number(held._sum?.grossIqd || 0),
    heldNetIqd: Number(held._sum?.netSellerIqd || 0),
    releasedCount: released._count?._all || 0,
    releasedNetIqd: Number(released._sum?.netSellerIqd || 0),
    feeRevenueIqd: Number(feeAgg._sum?.netIqd || 0),
    paidOutIqd: Number(paidOut._sum?.amountIqd || 0),
    sellerPayableIqd: Math.max(0, credits - debits)
  };
}

export class PlatformFinanceController {
  /** GET /api/platform/organizations/:id/finance */
  static async organizationFinance(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      const id = String(req.params.id || '');
      const org = await prisma.seller.findUnique({ where: { id }, select: { id: true, name: true } });
      if (!org) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });

      const finance = await orgFinanceTotals(id);
      const settlements = await (prisma as any).orderSettlement.findMany({
        where: { sellerId: id },
        orderBy: { updatedAt: 'desc' },
        take: 30
      });
      const payouts = await (prisma as any).payoutRequest.findMany({
        where: { sellerId: id },
        orderBy: { createdAt: 'desc' },
        take: 30
      });

      res.json({
        status: 'ok',
        finance,
        settlements: settlements.map(mapSettlement),
        payouts: payouts.map(mapPayout)
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/finance/summary */
  static async financeSummary(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      const [held, releasable, feeAgg, pendingPayouts, paidPayouts] = await Promise.all([
        (prisma as any).orderSettlement.aggregate({
          where: { status: 'HELD' },
          _sum: { grossIqd: true, netSellerIqd: true, feeIqd: true },
          _count: { _all: true }
        }),
        (prisma as any).orderSettlement.aggregate({
          where: { status: 'RELEASABLE' },
          _sum: { netSellerIqd: true },
          _count: { _all: true }
        }),
        (prisma as any).platformLedgerEntry.aggregate({
          where: { accountType: 'PLATFORM_REVENUE' },
          _sum: { netIqd: true }
        }),
        (prisma as any).payoutRequest.aggregate({
          where: { status: { in: ['PENDING', 'PROCESSING'] } },
          _sum: { amountIqd: true },
          _count: { _all: true }
        }),
        (prisma as any).payoutRequest.aggregate({
          where: { status: 'PAID' },
          _sum: { amountIqd: true },
          _count: { _all: true }
        })
      ]);

      res.json({
        status: 'ok',
        summary: {
          heldCount: held._count?._all || 0,
          heldGrossIqd: Number(held._sum?.grossIqd || 0),
          heldNetIqd: Number(held._sum?.netSellerIqd || 0),
          heldFeeIqd: Number(held._sum?.feeIqd || 0),
          releasableCount: releasable._count?._all || 0,
          releasableNetIqd: Number(releasable._sum?.netSellerIqd || 0),
          feeRevenueIqd: Number(feeAgg._sum?.netIqd || 0),
          pendingPayoutCount: pendingPayouts._count?._all || 0,
          pendingPayoutIqd: Number(pendingPayouts._sum?.amountIqd || 0),
          paidPayoutCount: paidPayouts._count?._all || 0,
          paidPayoutIqd: Number(paidPayouts._sum?.amountIqd || 0)
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/settlements */
  static async listSettlements(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const status = String(req.query.status || '').trim().toUpperCase();
      const sellerId = String(req.query.sellerId || '').trim();
      const where: any = {};
      if (status && status !== 'ALL') {
        if (status === 'OPEN') where.status = { in: ['HELD', 'RELEASABLE'] };
        else where.status = status;
      }
      if (sellerId) where.sellerId = sellerId;

      const [total, rows] = await Promise.all([
        (prisma as any).orderSettlement.count({ where }),
        (prisma as any).orderSettlement.findMany({
          where,
          orderBy: { updatedAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: { seller: { select: { name: true } } }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map(mapSettlement)
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/settlements/:id/release */
  static async releaseSettlementById(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.write')) return;
      if (!requirePlatformOwner(req, res)) return;
      const id = String(req.params.id || '');
      const row = await (prisma as any).orderSettlement.findUnique({ where: { id } });
      if (!row) return res.status(404).json({ error: 'Settlement not found', errorKey: 'err_settlement_not_found' });

      if (row.status === 'HELD') {
        await (prisma as any).orderSettlement.update({
          where: { id },
          data: { status: 'RELEASABLE' }
        });
      }
      const result = await releaseSettlement(row.orderId);
      if (!result.ok) {
        return res.status(400).json({
          error: `Cannot release: ${result.reason}`,
          errorKey: 'err_settlement_release_failed',
          reason: result.reason
        });
      }
      await writePlatformAudit(req, 'settlement.release', 'OrderSettlement', id, {
        orderId: row.orderId,
        sellerId: row.sellerId,
        already: !!(result as any).already
      });
      res.json({ status: 'ok', result });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/settlements/bulk-release */
  static async bulkReleaseSettlements(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.write')) return;
      if (!requirePlatformOwner(req, res)) return;
      const ids: string[] = Array.isArray(req.body?.ids)
        ? req.body.ids.map((x: any) => String(x)).filter(Boolean).slice(0, 100)
        : [];
      if (!ids.length) {
        return res.status(400).json({ error: 'ids required', errorKey: 'err_validation' });
      }
      let released = 0;
      let errors = 0;
      for (const id of ids) {
        try {
          const row = await (prisma as any).orderSettlement.findUnique({ where: { id } });
          if (!row) {
            errors += 1;
            continue;
          }
          if (row.status === 'HELD') {
            await (prisma as any).orderSettlement.update({
              where: { id },
              data: { status: 'RELEASABLE' }
            });
          }
          const result = await releaseSettlement(row.orderId);
          if (result.ok) released += 1;
          else errors += 1;
        } catch {
          errors += 1;
        }
      }
      await writePlatformAudit(req, 'settlement.bulk_release', 'OrderSettlement', null, {
        ids,
        released,
        errors
      });
      res.json({ status: 'ok', released, errors });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/payouts */
  static async listPayouts(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      const sellerId = String(req.query.sellerId || '').trim();
      const status = String(req.query.status || '').trim().toUpperCase();
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 50));
      const where: any = {};
      if (sellerId) where.sellerId = sellerId;
      if (status && status !== 'ALL') where.status = status;

      const [total, rows] = await Promise.all([
        (prisma as any).payoutRequest.count({ where }),
        (prisma as any).payoutRequest.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: { seller: { select: { name: true } } }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map(mapPayout)
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/payouts */
  static async createPayout(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.write')) return;
      if (!requirePlatformOwner(req, res)) return;
      const sellerId = String(req.body?.sellerId || '').trim();
      const amountIqd = Math.round(Number(req.body?.amountIqd || 0));
      const provider = String(req.body?.provider || 'manual').trim() || 'manual';
      const note = req.body?.note != null ? String(req.body.note).trim().slice(0, 2000) : null;
      if (!sellerId || amountIqd <= 0) {
        return res.status(400).json({ error: 'sellerId and positive amountIqd required', errorKey: 'err_validation' });
      }
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });

      const actor = (req as any).PlatformOperator;
      const row = await (prisma as any).payoutRequest.create({
        data: {
          sellerId,
          amountIqd,
          provider,
          status: 'PENDING',
          createdBy: actor?.id || 'PLATFORM',
          staffNote: note
        },
        include: { seller: { select: { name: true } } }
      });
      await writePlatformAudit(req, 'payout.create', 'PayoutRequest', row.id, {
        sellerId,
        amountIqd
      });
      res.json({ status: 'ok', payout: mapPayout(row) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/payouts/:id/mark-paid */
  static async markPayoutPaid(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.write')) return;
      if (!requirePlatformOwner(req, res)) return;
      const id = String(req.params.id || '');
      const externalRef =
        req.body?.externalRef != null ? String(req.body.externalRef).trim().slice(0, 200) : null;
      const evidenceNote =
        req.body?.note != null ? String(req.body.note).trim().slice(0, 2000) : null;

      const row = await (prisma as any).payoutRequest.findUnique({ where: { id } });
      if (!row) return res.status(404).json({ error: 'Payout not found', errorKey: 'err_payout_not_found' });
      if (row.status === 'PAID') {
        return res.json({ status: 'ok', already: true });
      }

      const now = new Date();
      const amount = Number(row.amountIqd);
      // Seller wallet rows have no idempotency key. Claim PAID first so a
      // double-click or overlapping staff request cannot debit twice.
      const claimed = await prisma.$transaction(async (tx: any) => {
        const won = await claimPayoutPaid(tx, id, {
          status: 'PAID',
          paidAt: now,
          externalRef: externalRef || row.externalRef,
          staffNote: evidenceNote
            ? [row.staffNote, evidenceNote].filter(Boolean).join(' | ').slice(0, 2000)
            : row.staffNote
        });
        if (!won) return false;
        try {
          await tx.platformLedgerEntry.create({
            data: {
              accountType: 'SELLER_PAID',
              entryType: 'PAYOUT',
              sellerId: row.sellerId,
              paymentMethod: row.provider,
              grossIqd: amount,
              feeIqd: 0,
              netIqd: amount,
              idempotencyKey: `payout:${id}:paid`,
              meta: { externalRef }
            }
          });
        } catch (err: any) {
          if (!String(err?.code || '').includes('P2002')) throw err;
        }
        await tx.walletLedgerEntry.create({
          data: {
            sellerId: row.sellerId,
            provider: row.provider || 'manual',
            direction: 'debit',
            amountIqd: amount,
            note: `Payout paid ${id}${externalRef ? ` ref=${externalRef}` : ''}`
          }
        });
        return true;
      });

      if (!claimed) {
        return res.json({ status: 'ok', already: true });
      }

      await writePlatformAudit(req, 'payout.mark_paid', 'PayoutRequest', id, {
        amountIqd: amount,
        externalRef
      });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/ledger */
  static async listLedger(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const sellerId = String(req.query.sellerId || '').trim();
      const accountType = String(req.query.accountType || '').trim();
      const where: any = {};
      if (sellerId) where.sellerId = sellerId;
      if (accountType) where.accountType = accountType;

      const [total, rows] = await Promise.all([
        (prisma as any).platformLedgerEntry.count({ where }),
        (prisma as any).platformLedgerEntry.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: { seller: { select: { name: true } } }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((r: any) => ({
          id: r.id,
          accountType: r.accountType,
          entryType: r.entryType,
          sellerId: r.sellerId,
          sellerName: r.seller?.name || null,
          orderId: r.orderId,
          paymentMethod: r.paymentMethod,
          grossIqd: Number(r.grossIqd),
          feeIqd: Number(r.feeIqd),
          netIqd: Number(r.netIqd),
          idempotencyKey: r.idempotencyKey,
          createdAt: r.createdAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
