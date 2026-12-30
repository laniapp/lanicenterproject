import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { requireTenantSellerId } from '../middleware/sellerTenant.js';
import {
  notifySellerStaff,
  removeSellerDeviceToken,
  upsertSellerDeviceToken
} from '../services/sellerPush.js';

function parsePositiveInt(raw: unknown, fallback: number): number {
  const n = Number(raw);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : fallback;
}

/** Supplier-safe labels for earnings history rows. */
function mapEarningsLedgerRow(row: any) {
  const direction = String(row.direction || '').toLowerCase();
  const provider = String(row.provider || '').toLowerCase();
  const note = String(row.note || '');
  let kind = 'other';
  if (direction === 'credit' && (provider === 'settlement' || /settlement release|released to earnings/i.test(note))) {
    kind = 'settlement_release';
  } else if (
    direction === 'debit' &&
    (/payout paid|paid by staff/i.test(note) || provider === 'manual')
  ) {
    kind = 'staff_payout';
  } else if (direction === 'credit') {
    kind = 'credit';
  } else if (direction === 'debit') {
    kind = 'debit';
  }
  return {
    id: row.id,
    sellerId: row.sellerId,
    provider: row.provider,
    direction: row.direction,
    amountIqd: Number(row.amountIqd),
    orderId: row.orderId || null,
    note: row.note || '',
    createdAt: row.createdAt,
    kind
  };
}

function dateRange(req: Request): { from: Date; to: Date } {
  const to = req.query.to ? new Date(String(req.query.to)) : new Date();
  const from = req.query.from
    ? new Date(String(req.query.from))
    : new Date(to.getTime() - 30 * 24 * 60 * 60 * 1000);
  if (!Number.isFinite(from.getTime())) from.setTime(Date.now() - 30 * 24 * 60 * 60 * 1000);
  if (!Number.isFinite(to.getTime())) to.setTime(Date.now());
  return { from, to };
}

export class SellerOpsController {
  static async pushConfig(req: Request, res: Response) {
    try {
      const user = (req as any).user;
      if (!user?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      const { publicNtfyConfig, ntfyTopicForSellerStaff, ntfyConfigured } = await import(
        '../services/ntfyPush.js'
      );
      const { isSellerPushConfigured } = await import('../services/sellerPush.js');
      const topic = ntfyTopicForSellerStaff(String(user.id));
      res.setHeader('Cache-Control', 'no-store');
      res.json({
        configured: isSellerPushConfigured(),
        provider: 'ntfy',
        ntfy: publicNtfyConfig({ topic })
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load push config' });
    }
  }

  static async registerPushToken(req: Request, res: Response) {
    try {
      const user = (req as any).user;
      if (!user?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      const token = String(req.body?.token || '').trim();
      const platform = String(req.body?.platform || 'unknown').trim();
      const isNtfy =
        platform.toLowerCase() === 'ntfy' ||
        token.startsWith('lani-s-') ||
        token.startsWith('ntfy:');
      if (token.length < (isNtfy ? 8 : 20)) {
        return res.status(400).json({ error: 'Invalid push token', errorKey: 'err_push_token' });
      }
      await upsertSellerDeviceToken({
        sellerStaffId: user.id,
        token,
        platform,
        lang: req.body?.lang || req.get('accept-language')
      });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to register push token' });
    }
  }

  static async unregisterPushToken(req: Request, res: Response) {
    try {
      const user = (req as any).user;
      if (!user?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      await removeSellerDeviceToken(user.id, String(req.body?.token || req.query.token || ''));
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to unregister push token' });
    }
  }

  static async listNotifications(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 30), 100);
      const where: any = {
        sellerId,
        OR: [{ staffId: null }, { staffId: user?.id }]
      };
      const [items, total, unread] = await Promise.all([
        (prisma as any).sellerNotification.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize
        }),
        (prisma as any).sellerNotification.count({ where }),
        (prisma as any).sellerNotification.count({
          where: { ...where, readAt: null }
        })
      ]);
      res.json({ items, total, page, pageSize, unread });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  /** Client/toast inbox write — shared by website bell + Flutter notifications screen. */
  static async createNotification(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      const rawType = String(req.body?.type || 'success').trim().toLowerCase();
      const type =
        rawType === 'error' || rawType === 'toast_error'
          ? 'toast_error'
          : rawType === 'warning' || rawType === 'toast_warning'
            ? 'toast_warning'
            : rawType === 'info' || rawType === 'toast_info'
              ? 'toast_info'
              : rawType.startsWith('toast_') || rawType.includes('_')
                ? rawType.slice(0, 48)
                : 'toast_success';
      const message = String(req.body?.message || req.body?.body || req.body?.title || '')
        .trim()
        .slice(0, 2000);
      if (!message) {
        return res.status(400).json({ error: 'Message required', errorKey: 'err_message_required' });
      }
      const key = String(req.body?.key || '').trim().slice(0, 120) || null;
      const title = String(req.body?.title || message).trim().slice(0, 200);
      const row = await (prisma as any).sellerNotification.create({
        data: {
          sellerId,
          staffId: user?.id || null,
          type,
          title,
          body: message,
          payload: {
            source: 'toast',
            ...(key ? { key } : {}),
            ...(req.body?.payload && typeof req.body.payload === 'object'
              ? req.body.payload
              : {})
          }
        }
      });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({
          type: 'notifications',
          sellerId,
          payload: { action: 'create', id: row.id }
        });
      } catch { /* ignore */ }
      res.json({ notification: row, status: 'ok' });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async unreadCount(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      const unread = await (prisma as any).sellerNotification.count({
        where: {
          sellerId,
          readAt: null,
          OR: [{ staffId: null }, { staffId: user?.id }]
        }
      });
      res.json({ unread });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async markNotificationRead(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { id } = req.params;
      await (prisma as any).sellerNotification.updateMany({
        where: { id, sellerId },
        data: { readAt: new Date() }
      });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async markAllNotificationsRead(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      await (prisma as any).sellerNotification.updateMany({
        where: {
          sellerId,
          readAt: null,
          OR: [{ staffId: null }, { staffId: user?.id }]
        },
        data: { readAt: new Date() }
      });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'notifications', sellerId, payload: { action: 'read-all' } });
      } catch { /* ignore */ }
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async clearNotifications(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      await (prisma as any).sellerNotification.deleteMany({
        where: {
          sellerId,
          OR: [{ staffId: null }, { staffId: user?.id }]
        }
      });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'notifications', sellerId, payload: { action: 'clear' } });
      } catch { /* ignore */ }
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async updateNotifPrefs(req: Request, res: Response) {
    try {
      const user = (req as any).user;
      if (!user?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      const prefs = req.body?.prefs && typeof req.body.prefs === 'object' ? req.body.prefs : {};
      await prisma.sellerStaff.update({
        where: { id: user.id },
        data: { notifPrefsJson: JSON.stringify(prefs) } as any
      });
      res.json({ status: 'ok', prefs });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async getNotifPrefs(req: Request, res: Response) {
    try {
      const user = (req as any).user;
      if (!user?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
      const row = await prisma.sellerStaff.findUnique({
        where: { id: user.id },
        select: { notifPrefsJson: true } as any
      });
      let prefs: Record<string, boolean> = {
        orders: true,
        chat: true,
        stock: true,
        new_order: true,
        order_status: true,
        order_cancelled: true,
        payment_received: true,
        chat_message: true,
        low_stock: true,
        review_received: true,
        staff_login: false
      };
      try {
        const raw = (row as any)?.notifPrefsJson;
        if (raw) {
          const parsed = typeof raw === 'string' ? JSON.parse(raw) : raw;
          if (parsed && typeof parsed === 'object') {
            for (const [k, v] of Object.entries(parsed)) {
              if (typeof v === 'boolean') prefs[k] = v;
            }
            // Legacy aliases
            if (parsed.orders === false) {
              prefs.new_order = false;
              prefs.order_status = false;
            }
            if (parsed.chat === false) prefs.chat_message = false;
            if (parsed.stock === false) prefs.low_stock = false;
          }
        }
      } catch {
        /* defaults */
      }
      res.json({ status: 'ok', prefs });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async salesReport(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { from, to } = dateRange(req);
      const groupBy = String(req.query.groupBy || 'day').toLowerCase() === 'week' ? 'week' : 'day';
      const orders = await (prisma as any).order.findMany({
        where: { sellerId, createdAt: { gte: from, lte: to } },
        select: { id: true, createdAt: true, totalUsd: true, codAmountIqd: true, status: true }
      });
      const bucket = new Map<string, { orders: number; revenueIqd: number; revenueUsd: number }>();
      for (const o of orders) {
        const d = new Date(o.createdAt);
        let key: string;
        if (groupBy === 'week') {
          const tmp = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
          const day = tmp.getUTCDay() || 7;
          tmp.setUTCDate(tmp.getUTCDate() + 4 - day);
          const yearStart = new Date(Date.UTC(tmp.getUTCFullYear(), 0, 1));
          const week = Math.ceil(((tmp.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
          key = `${tmp.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
        } else {
          key = d.toISOString().slice(0, 10);
        }
        const row = bucket.get(key) || { orders: 0, revenueIqd: 0, revenueUsd: 0 };
        row.orders += 1;
        row.revenueIqd += Number(o.codAmountIqd || 0);
        row.revenueUsd += Number(o.totalUsd || 0);
        bucket.set(key, row);
      }
      const series = [...bucket.entries()]
        .sort((a, b) => a[0].localeCompare(b[0]))
        .map(([period, v]) => ({ period, ...v }));
      const totalOrders = orders.length;
      const revenueIqd = orders.reduce((s: number, o: any) => s + Number(o.codAmountIqd || 0), 0);
      const revenueUsd = orders.reduce((s: number, o: any) => s + Number(o.totalUsd || 0), 0);
      res.json({
        from,
        to,
        groupBy,
        totalOrders,
        revenueIqd,
        revenueUsd,
        aovIqd: totalOrders ? revenueIqd / totalOrders : 0,
        series
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async topProductsReport(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { from, to } = dateRange(req);
      const limit = Math.min(parsePositiveInt(req.query.limit, 10), 50);
      const lines = await (prisma as any).orderLine.findMany({
        where: {
          order: { sellerId, createdAt: { gte: from, lte: to } }
        },
        select: {
          productId: true,
          name: true,
          sku: true,
          quantity: true,
          lineTotal: true,
          order: { select: { exchangeRate: true } }
        }
      });
      const map = new Map<
        string,
        { productId: string; name: string; sku: string; qty: number; revenue: number; revenueIqd: number }
      >();
      for (const line of lines) {
        const id = String(line.productId || line.sku || line.name);
        const row = map.get(id) || {
          productId: String(line.productId || ''),
          name: String(line.name || ''),
          sku: String(line.sku || ''),
          qty: 0,
          revenue: 0,
          revenueIqd: 0
        };
        row.qty += Number(line.quantity || 0);
        const raw = Number(line.lineTotal || 0);
        const rate = Number(line.order?.exchangeRate || 0);
        // Marketplace lines are integer IQD; legacy USD lines are small and need FX.
        const iqd =
          raw > 0 && raw < 1000 && rate > 100 ? Math.round(raw * rate) : Math.round(raw);
        row.revenueIqd += iqd;
        row.revenue += iqd;
        map.set(id, row);
      }
      const items = [...map.values()].sort((a, b) => b.qty - a.qty).slice(0, limit);
      res.json({ from, to, items });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async statusBreakdown(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { from, to } = dateRange(req);
      const grouped = await (prisma as any).order.groupBy({
        by: ['status'],
        where: { sellerId, createdAt: { gte: from, lte: to } },
        _count: { _all: true }
      });
      res.json({
        from,
        to,
        items: grouped.map((g: any) => ({ status: g.status, count: g._count?._all || 0 }))
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async productInsights(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { from, to } = dateRange(req);
      const events = await (prisma as any).productInsightEvent.groupBy({
        by: ['productId', 'type'],
        where: { sellerId, createdAt: { gte: from, lte: to } },
        _count: { _all: true }
      });
      const byProduct = new Map<string, { views: number; clicks: number; addToCart: number }>();
      for (const e of events) {
        const row = byProduct.get(e.productId) || { views: 0, clicks: 0, addToCart: 0 };
        const c = e._count?._all || 0;
        if (e.type === 'view') row.views += c;
        else if (e.type === 'click') row.clicks += c;
        else if (e.type === 'add_to_cart') row.addToCart += c;
        byProduct.set(e.productId, row);
      }
      const sold = await (prisma as any).orderLine.groupBy({
        by: ['productId'],
        where: { order: { sellerId, createdAt: { gte: from, lte: to } } },
        _sum: { quantity: true }
      });
      const soldMap = new Map<string, number>(
        sold.map((s: any) => [String(s.productId), Number(s._sum?.quantity || 0)])
      );
      const items = [...byProduct.entries()].map(([productId, v]) => {
        const ordersQty = soldMap.get(productId) || 0;
        return {
          productId,
          ...v,
          ordersQty,
          conversion: v.views > 0 ? ordersQty / v.views : 0
        };
      });
      const totals = items.reduce(
        (acc, i) => {
          acc.views += i.views;
          acc.clicks += i.clicks;
          acc.ordersQty += i.ordersQty;
          return acc;
        },
        { views: 0, clicks: 0, ordersQty: 0 }
      );
      res.json({
        from,
        to,
        totals: {
          ...totals,
          conversion: totals.views > 0 ? totals.ordersQty / totals.views : 0
        },
        items
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async todayReport(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const start = new Date();
      start.setHours(0, 0, 0, 0);
      const orders = await (prisma as any).order.findMany({
        where: { sellerId, createdAt: { gte: start } },
        select: { codAmountIqd: true, totalUsd: true, status: true }
      });
      res.json({
        orders: orders.length,
        revenueIqd: orders.reduce((s: number, o: any) => s + Number(o.codAmountIqd || 0), 0),
        revenueUsd: orders.reduce((s: number, o: any) => s + Number(o.totalUsd || 0), 0),
        pending: orders.filter((o: any) => o.status === 'PENDING' || o.status === 'PROCESSING').length
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async ingestInsight(req: Request, res: Response) {
    try {
      const productId = String(req.body?.productId || '').trim();
      const type = String(req.body?.type || '').trim().toLowerCase();
      if (!productId || !['view', 'click', 'add_to_cart'].includes(type)) {
        return res.status(400).json({ error: 'Invalid insight', errorKey: 'err_validation' });
      }
      const product = await (prisma as any).product.findFirst({
        where: { id: productId },
        select: { id: true, sellerId: true }
      });
      if (!product?.sellerId) return res.json({ status: 'ok' });
      await (prisma as any).productInsightEvent.create({
        data: {
          sellerId: product.sellerId,
          productId: product.id,
          type,
          buyerId: (req as any).buyer?.id || null
        }
      });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to record insight' });
    }
  }

  static async accountingSummary(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      try {
        const { confirmPendingWalletTopups } = await import('./walletController.js');
        await confirmPendingWalletTopups({ sellerId });
      } catch (err: any) {
        console.warn('[wallet] pending seller top-up sweep skipped', err?.message || err);
      }
      const { from, to } = dateRange(req);
      const seller = await prisma.seller.findUnique({
        where: { id: sellerId },
        select: { platformFeePercent: true } as any
      });
      const ledger = await (prisma as any).walletLedgerEntry.findMany({
        where: { sellerId, createdAt: { gte: from, lte: to } },
        select: { direction: true, amountIqd: true, provider: true }
      });
      let credits = 0;
      let debits = 0;
      for (const row of ledger) {
        const amt = Number(row.amountIqd || 0);
        if (row.direction === 'credit') credits += amt;
        else debits += amt;
      }
      const held = await (prisma as any).orderSettlement.aggregate({
        where: {
          sellerId,
          status: { in: ['HELD', 'RELEASABLE'] },
          createdAt: { gte: from, lte: to }
        },
        _sum: { netSellerIqd: true },
        _count: { _all: true }
      });
      const feePercent = Number((seller as any)?.platformFeePercent ?? 8);
      res.json({
        // No seller wallets — marketplace holds funds.
        wallets: { fib: 0, fastpay: 0, zain: 0, qi: 0 },
        earnings: {
          releasedNet: credits,
          paidOut: debits,
          balance: credits - debits,
          heldNet: Number(held._sum?.netSellerIqd || 0),
          heldCount: held._count?._all || 0
        },
        period: { from, to, credits, debits, net: credits - debits },
        feePercent,
        estimatedFees: 0,
        pendingPayouts: { count: 0, amountIqd: 0 }
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async accountingLedger(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 30), 100);
      const [rows, total] = await Promise.all([
        (prisma as any).walletLedgerEntry.findMany({
          where: { sellerId },
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize
        }),
        (prisma as any).walletLedgerEntry.count({ where: { sellerId } })
      ]);
      const items = rows.map((row: any) => mapEarningsLedgerRow(row));
      res.json({ items, total, page, pageSize });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  /** Per-order held → releasable → released (supplier-visible, read-only). */
  static async listSettlements(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 20), 100);
      const statusFilter = String(req.query.status || '').trim().toUpperCase();
      const where: any = { sellerId };
      if (statusFilter && statusFilter !== 'ALL') {
        if (statusFilter === 'OPEN') {
          where.status = { in: ['HELD', 'RELEASABLE'] };
        } else {
          where.status = statusFilter;
        }
      }
      const [rows, total] = await Promise.all([
        (prisma as any).orderSettlement.findMany({
          where,
          orderBy: [{ updatedAt: 'desc' }, { createdAt: 'desc' }],
          skip: (page - 1) * pageSize,
          take: pageSize
        }),
        (prisma as any).orderSettlement.count({ where })
      ]);
      const items = rows.map((s: any) => ({
        id: s.id,
        orderId: s.orderId,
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
      }));
      res.json({ items, total, page, pageSize });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async listPayouts(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const items = await (prisma as any).payoutRequest.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' },
        take: 100
      });
      res.json({ items });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async createPayout(_req: Request, res: Response) {
    res.status(403).json({
      error: 'Seller payouts disabled. Platform Staff settles suppliers.',
      errorKey: 'err_seller_payouts_disabled'
    });
  }

  static async listOrderMessages(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const { id } = req.params;
      const order = await (prisma as any).order.findFirst({ where: { id, sellerId } });
      if (!order) return res.status(404).json({ error: 'Order not found', errorKey: 'err_order_not_found_org' });
      let thread = await (prisma as any).orderThread.findUnique({ where: { orderId: id } });
      if (!thread) {
        thread = await (prisma as any).orderThread.create({
          data: { orderId: id, sellerId, buyerId: order.buyerId || null }
        });
      }
      const messages = await (prisma as any).orderMessage.findMany({
        where: { threadId: thread.id },
        orderBy: { createdAt: 'asc' },
        take: 500
      });
      await (prisma as any).orderMessage.updateMany({
        where: { threadId: thread.id, readAtSeller: null, senderType: 'BUYER' },
        data: { readAtSeller: new Date() }
      });
      res.json({ threadId: thread.id, messages });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async postOrderMessage(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const user = (req as any).user;
      const { id } = req.params;
      const body = String(req.body?.body || '').trim().slice(0, 2000);
      if (!body) return res.status(400).json({ error: 'Message required', errorKey: 'err_validation' });
      const order = await (prisma as any).order.findFirst({ where: { id, sellerId } });
      if (!order) return res.status(404).json({ error: 'Order not found', errorKey: 'err_order_not_found_org' });
      let thread = await (prisma as any).orderThread.findUnique({ where: { orderId: id } });
      if (!thread) {
        thread = await (prisma as any).orderThread.create({
          data: { orderId: id, sellerId, buyerId: order.buyerId || null }
        });
      }
      const message = await (prisma as any).orderMessage.create({
        data: {
          threadId: thread.id,
          senderType: 'SELLER_STAFF',
          senderId: user.id,
          body,
          readAtSeller: new Date()
        }
      });
      await (prisma as any).orderThread.update({
        where: { id: thread.id },
        data: { updatedAt: new Date() }
      });
      if (order.buyerId) {
        const { notifyBuyerOrderUpdate } = await import('../services/buyerPush.js');
        void notifyBuyerOrderUpdate({
          buyerId: order.buyerId,
          orderId: id,
          status: 'PROCESSING'
        });
      }
      const { publishLive } = await import('../services/liveBus.js');
      publishLive({
        type: 'chat',
        sellerId,
        payload: { orderId: id, threadId: thread.id, action: 'message', from: 'seller' }
      });
      res.json({ status: 'ok', message });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async listSellerReviews(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const items = await (prisma as any).sellerReview.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' },
        take: 100,
        include: { buyer: { select: { id: true, name: true } } }
      });
      res.json({
        items: items.map((r: any) => ({
          id: r.id,
          rating: r.rating,
          comment: r.comment,
          createdAt: r.createdAt,
          buyerName: r.buyer?.name || ''
        }))
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async listAuditLogs(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 10), 100);
      const search = String(req.query.search || '').trim();
      const kind = String(req.query.kind || 'ALL').trim().toUpperCase();
      const sortRaw = String(req.query.sort || 'timestamp:desc');
      const [sortField, sortDirRaw] = sortRaw.split(':');
      const sortDir = sortDirRaw === 'asc' ? 'asc' : 'desc';

      const kindPatterns: Record<string, string[]> = {
        LOGIN: ['login.success', 'POST /api/auth/logout', 'POST /api/auth/login'],
        ORDERS: ['/api/orders', '/api/accounting/'],
        PRODUCTS: ['/api/products', '/api/admin/ai/'],
        CATEGORIES: ['/api/categories'],
        TEAM: ['staff.', '/api/admins', '/api/roles'],
        SETTINGS: ['/api/settings', '/api/auth/notif-prefs', '/api/auth/update-account'],
        SECURITY: ['/api/auth/totp', '/api/auth/2fa', '/api/auth/passkey', '/api/auth/keys', '/api/auth/revoke', '/api/auth/confirm-enable', '/api/auth/disable-2fa']
      };

      const andParts: any[] = [{ sellerStaff: { sellerId } }];

      if (kind !== 'ALL' && kindPatterns[kind]) {
        andParts.push({
          OR: kindPatterns[kind].map((p) => ({ action: { contains: p } }))
        });
      }

      if (search) {
        andParts.push({
          OR: [
            { action: { contains: search, mode: 'insensitive' } },
            { ipAddress: { contains: search, mode: 'insensitive' } },
            { sellerStaff: { name: { contains: search, mode: 'insensitive' } } },
            { sellerStaff: { email: { contains: search, mode: 'insensitive' } } }
          ]
        });
      }

      const where = { AND: andParts };

      let orderBy: any = { timestamp: sortDir };
      if (sortField === 'actor' || sortField === 'actorName') {
        orderBy = { sellerStaff: { name: sortDir } };
      } else if (sortField === 'action') {
        orderBy = { action: sortDir };
      } else if (sortField === 'ip' || sortField === 'ipAddress') {
        orderBy = { ipAddress: sortDir };
      }

      const [rows, total] = await Promise.all([
        prisma.auditLog.findMany({
          where,
          orderBy,
          skip: (page - 1) * pageSize,
          take: pageSize,
          select: {
            id: true,
            action: true,
            timestamp: true,
            metadata: true,
            ipAddress: true,
            sellerStaffId: true,
            sellerStaff: {
              select: { id: true, name: true, email: true, role: true }
            }
          }
        }),
        prisma.auditLog.count({ where })
      ]);

      const items = rows.map((row) => {
        const meta = (row.metadata || {}) as Record<string, unknown>;
        const locParts = [meta.city, meta.country, meta.region].filter((x) => !!x && String(x).trim());
        const location =
          String(meta.location || meta.label || '') ||
          (locParts.length ? locParts.map(String).join(', ') : '');
        return {
          id: row.id,
          action: row.action,
          timestamp: row.timestamp,
          ipAddress: row.ipAddress,
          metadata: meta,
          sellerStaffId: row.sellerStaffId,
          actorName: row.sellerStaff?.name || '',
          actorEmail: row.sellerStaff?.email || '',
          actorRole: row.sellerStaff?.role || '',
          location: location || null,
          statusCode: meta.statusCode ?? null
        };
      });

      const totalPages = Math.max(1, Math.ceil(total / pageSize) || 1);
      res.json({ items, total, page, pageSize, totalPages });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }
}

/** Helper for other modules: credit wallet ledger. */
export async function recordWalletLedger(opts: {
  sellerId: string;
  provider: string;
  direction: 'credit' | 'debit';
  amountIqd: number;
  orderId?: string;
  note?: string;
}): Promise<void> {
  const amount = Math.round(Number(opts.amountIqd) || 0);
  if (!opts.sellerId || amount <= 0) return;
  try {
    await (prisma as any).walletLedgerEntry.create({
      data: {
        sellerId: opts.sellerId,
        provider: opts.provider,
        direction: opts.direction,
        amountIqd: amount,
        orderId: opts.orderId || null,
        note: opts.note || null
      }
    });
  } catch (err: any) {
    console.warn('[ledger] write failed', err?.message || err);
  }
}
