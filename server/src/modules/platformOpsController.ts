import { Request, Response } from 'express';
import bcrypt from 'bcryptjs';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import {
  lastSettlementJobAt,
  lastSettlementJobResult,
  requirePlatformOwner,
  requirePlatformPermission,
  writePlatformAudit
} from './platformShared.js';
import { publicProductId, resolveProductId } from '../utils/productVariants.js';
import { buyerLaneWhere, requestDataLane } from '../services/dataLane.js';
import { buyerIdsForQuery, publicIdsFor } from '../services/peopleDesk.js';
import { applyActiveStore, ensureStaffStore } from '../services/staffStores.js';

const orderTotalIqd = (o: any) => Number(o.codAmountIqd ?? o.totalUsd ?? 0);

const STORE_SETTING_KEYS = [
  'companyName',
  'companyNameCkb',
  'companyNameAr',
  'companyLogo',
  'sysStorePaused',
  'sysSupportPhone',
  'sysSupportWhatsapp',
  'storeBranches',
  'publicVerified',
  'publicTopRated',
];

function clipText(value: unknown, max: number) {
  return String(value ?? '').trim().slice(0, max);
}

function cleanMedia(value: unknown) {
  const raw = clipText(value, 500);
  if (!raw) return '';
  if (raw.startsWith('/') || /^https?:\/\//i.test(raw)) return raw;
  return '';
}

async function writeStoreSetting(sellerId: string, shortKey: string, value: string) {
  const key = `seller:${sellerId}:${shortKey}`;
  await prisma.setting.upsert({
    where: { key },
    update: { value },
    create: { key, value },
  });
}

async function applySellerFace(sellerId: string, body: Record<string, unknown>) {
  if (Object.prototype.hasOwnProperty.call(body, 'logo')) {
    const logo = cleanMedia(body.logo);
    if (logo) await writeStoreSetting(sellerId, 'companyLogo', logo);
  }
  if (body.verified === true) {
    await prisma.seller.update({
      where: { id: sellerId },
      data: {
        verificationStatus: 'APPROVED',
        verifiedAt: new Date(),
        isActive: true,
        suspendedAt: null,
        rejectionReason: null,
      },
    });
    await writeStoreSetting(sellerId, 'publicVerified', 'true');
  } else if (body.verified === false) {
    await writeStoreSetting(sellerId, 'publicVerified', 'false');
  }
}

export class PlatformOpsController {
  /** GET /api/platform/orders */
  static async listOrders(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.read')) return;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const q = String(req.query.q || '').trim();
      const status = String(req.query.status || '').trim().toUpperCase();
      const sellerId = String(req.query.sellerId || '').trim();
      const paymentStatus = String(req.query.paymentStatus || '').trim();
      const filter = String(req.query.filter || '').trim().toLowerCase(); // stuck_payment | undelivered | cod_risk

      const where: any = {};
      if (sellerId) where.sellerId = sellerId;
      if (status && status !== 'ALL') where.status = status;
      if (paymentStatus) where.paymentStatus = paymentStatus;
      if (q) {
        where.OR = [
          { id: { contains: q, mode: 'insensitive' } },
          { phone: { contains: q } },
          { customerName: { contains: q, mode: 'insensitive' } }
        ];
      }
      if (filter === 'stuck_payment') {
        where.status = 'AWAITING_PAYMENT';
        where.paymentStatus = { in: ['PENDING', 'PROCESSING', 'FAILED'] };
      } else if (filter === 'undelivered') {
        where.status = { in: ['PROCESSING', 'DISPATCHED'] };
        where.createdAt = { lte: new Date(Date.now() - 3 * 24 * 60 * 60 * 1000) };
      } else if (filter === 'cod_risk') {
        where.paymentMethod = 'COD';
        where.status = { in: ['PENDING', 'PROCESSING', 'DISPATCHED'] };
      } else if (filter === 'returns') {
        where.status = { in: ['RETURNED', 'FAILED'] };
      }

      const [total, rows] = await Promise.all([
        prisma.order.count({ where }),
        prisma.order.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: {
            seller: { select: { id: true, name: true } },
            buyer: { select: { id: true, name: true, phone: true, email: true } }
          }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((o) => ({
          id: o.id,
          status: o.status,
          customerName: o.customerName,
          phone: o.phone,
          sellerId: o.sellerId,
          sellerName: o.seller?.name || null,
          buyerId: o.buyerId,
          buyerName: o.buyer?.name || null,
          totalIqd: orderTotalIqd(o),
          paymentMethod: o.paymentMethod,
          paymentStatus: o.paymentStatus,
          governorate: o.governorate,
          createdAt: o.createdAt,
          updatedAt: o.updatedAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/orders/:id */
  static async getOrder(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.read')) return;
      const id = String(req.params.id || '');
      const order = await prisma.order.findUnique({
        where: { id },
        include: {
          seller: { select: { id: true, name: true, phone: true } },
          buyer: { select: { id: true, name: true, phone: true, email: true, isActive: true } },
          lines: true,
          settlement: true
        }
      });
      if (!order) return res.status(404).json({ error: 'Order not found', errorKey: 'err_order_not_found' });

      const noteKey = `platform:orderNote:${id}`;
      const noteRow = await prisma.setting.findUnique({ where: { key: noteKey } });

      res.json({
        status: 'ok',
        order: {
          id: order.id,
          status: order.status,
          customerName: order.customerName,
          phone: order.phone,
          governorate: order.governorate,
          district: order.district,
          landmark: order.landmark,
          totalIqd: orderTotalIqd(order),
          paymentMethod: order.paymentMethod,
          paymentStatus: order.paymentStatus,
          paymentMeta: order.paymentMeta,
          seller: order.seller,
          buyer: order.buyer,
          lines: order.lines,
          settlement: order.settlement
            ? {
              id: order.settlement.id,
              status: order.settlement.status,
              grossIqd: Number(order.settlement.grossIqd),
              feeIqd: Number(order.settlement.feeIqd),
              netSellerIqd: Number(order.settlement.netSellerIqd)
            }
            : null,
          internalNote: noteRow?.value || null,
          createdAt: order.createdAt,
          updatedAt: order.updatedAt
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/orders/:id/action */
  static async orderAction(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.write')) return;
      const id = String(req.params.id || '');
      const action = String(req.body?.action || '').trim().toLowerCase();
      const note = req.body?.note != null ? String(req.body.note).trim().slice(0, 2000) : null;
      const order = await prisma.order.findUnique({ where: { id } });
      if (!order) return res.status(404).json({ error: 'Order not found', errorKey: 'err_order_not_found' });

      if (action === 'force_cancel') {
        if (!requirePlatformOwner(req, res)) return;
        const { refundPaidWalletOrder } = await import('../services/laniBank.js');
        const refunded = await refundPaidWalletOrder(order);
        if (!refunded.ok) {
          return res.status(500).json({ error: 'Wallet refund failed.', errorKey: 'err_wallet_refund' });
        }
        const prevStatus = String(order.status || '').toUpperCase();
        const { holdLinesFromMeta, unpaidOnlineHold } = await import('../services/payments/unpaidHold.js');
        const { releaseStock } = await import('../services/payments/stock.js');
        const pendingHold = unpaidOnlineHold(order);
        if (pendingHold) {
          const claimed = await prisma.order.updateMany({
            where: { id, paymentStatus: 'PENDING' },
            data: { status: 'FAILED', paymentStatus: 'CANCELLED' }
          });
          if (claimed.count) {
            const lines = holdLinesFromMeta(order.paymentMeta);
            if (lines.length) await releaseStock(lines);
          }
        } else {
          await prisma.order.update({
            where: { id },
            data: { status: 'FAILED', paymentStatus: order.paymentStatus === 'PAID' ? order.paymentStatus : 'CANCELLED' }
          });
        }
        if (
          String(order.paymentMethod || '').toUpperCase() === 'COD' &&
          prevStatus !== 'DELIVERED' &&
          prevStatus !== 'FAILED'
        ) {
          const { stockLinesFromMeta, codStockHeld } = await import('../services/payments/stockMeta.js');
          const meta = (order as any).paymentMeta;
          const alreadyClosed = Boolean(
            meta && typeof meta === 'object' && String((meta as { stockClosedAt?: unknown }).stockClosedAt || '').trim()
          );
          if (codStockHeld(meta) && !alreadyClosed) {
            const claimed = await prisma.$executeRaw`
              UPDATE orders
              SET "paymentMeta" = jsonb_set(
                COALESCE("paymentMeta", '{}'::jsonb),
                '{stockClosedAt}',
                to_jsonb(${new Date().toISOString()}::text),
                true
              )
              WHERE id = ${id}
                AND COALESCE("paymentMeta"->>'stockClosedAt', '') = ''
            `;
            if (claimed && Number(claimed) >= 1) {
              const held = stockLinesFromMeta(meta);
              if (held.length) await releaseStock(held);
            }
          }
        }
        await writePlatformAudit(req, 'order.force_cancel', 'Order', id, { note });
      } else if (action === 'payment_exception') {
        await prisma.order.update({
          where: { id },
          data: { paymentStatus: 'EXCEPTION' }
        });
        await writePlatformAudit(req, 'order.payment_exception', 'Order', id, { note });
      } else if (action === 'note') {
        if (!note) return res.status(400).json({ error: 'note required', errorKey: 'err_validation' });
        const key = `platform:orderNote:${id}`;
        await prisma.setting.upsert({
          where: { key },
          create: { key, value: note },
          update: { value: note }
        });
        await writePlatformAudit(req, 'order.note', 'Order', id, { note });
      } else if (action === 'mark_return') {
        const { refundPaidWalletOrder } = await import('../services/laniBank.js');
        const refunded = await refundPaidWalletOrder(order);
        if (!refunded.ok) {
          return res.status(500).json({ error: 'Wallet refund failed.', errorKey: 'err_wallet_refund' });
        }
        const { appendTimeline } = await import('../services/orderTracking.js');
        const prevStatus = String(order.status || '').toUpperCase();
        let nextMeta: any = (order as any).paymentMeta || {};
        if (prevStatus === 'DELIVERED') {
          nextMeta = appendTimeline(nextMeta, 'DELIVERED', { by: 'platform' });
        }
        nextMeta = appendTimeline(nextMeta, 'RETURNED', { by: 'platform', note });
        await prisma.order.update({
          where: { id },
          data: { status: 'RETURNED', paymentMeta: nextMeta }
        });
        const { applyOrderStockClose } = await import('../services/payments/stock.js');
        await applyOrderStockClose(id);
        await writePlatformAudit(req, 'order.mark_return', 'Order', id, { note });
      } else if (action === 'delete') {
        const { refundPaidWalletOrder } = await import('../services/laniBank.js');
        const refunded = await refundPaidWalletOrder(order);
        if (!refunded.ok) {
          return res.status(500).json({ error: 'Wallet refund failed.', errorKey: 'err_wallet_refund' });
        }
        const { holdLinesFromMeta, unpaidOnlineHold } = await import('../services/payments/unpaidHold.js');
        const { releaseStock } = await import('../services/payments/stock.js');
        if (unpaidOnlineHold(order)) {
          const claimed = await prisma.order.updateMany({
            where: { id, paymentStatus: 'PENDING' },
            data: { status: 'FAILED', paymentStatus: 'CANCELLED' }
          });
          if (claimed.count) {
            const lines = holdLinesFromMeta(order.paymentMeta);
            if (lines.length) await releaseStock(lines);
          }
        } else if (String(order.paymentMethod || '').toUpperCase() === 'COD') {
          const { applyOrderStockClose } = await import('../services/payments/stock.js');
          await prisma.order.update({
            where: { id },
            data: { status: String(order.status || '').toUpperCase() === 'DELIVERED' ? order.status : 'CANCELLED' }
          });
          await applyOrderStockClose(id);
        }
        await prisma.$transaction(async (tx) => {
          await tx.setting.deleteMany({ where: { key: `platform:orderNote:${id}` } });
          await tx.order.delete({ where: { id } });
        });
        await writePlatformAudit(req, 'order.delete', 'Order', id, { note });
      } else {
        return res.status(400).json({ error: 'Unknown action', errorKey: 'err_validation' });
      }

      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/buyers */
  static async listBuyers(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'buyers.read')) return;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const q = String(req.query.q || '').trim();
      const isActiveRaw = req.query.isActive;
      const lane = requestDataLane(req as any);
      const where: any = buyerLaneWhere(lane);
      where.NOT = { isActive: false, name: 'Deleted' };
      if (q) {
        const matchedIds = await buyerIdsForQuery(q);
        where.OR = [
          { name: { contains: q, mode: 'insensitive' } },
          { phone: { contains: q } },
          { email: { contains: q, mode: 'insensitive' } },
          ...(matchedIds.length ? [{ id: { in: matchedIds } }] : [])
        ];
      }
      if (isActiveRaw === 'true' || isActiveRaw === 'false') {
        where.isActive = isActiveRaw === 'true';
      }

      const [total, rows] = await Promise.all([
        prisma.buyer.count({ where }),
        prisma.buyer.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: { _count: { select: { orders: true, addresses: true } } }
        })
      ]);

      const codes = await publicIdsFor('buyers', rows.map((b) => b.id));
      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((b) => ({
          id: b.id,
          publicId: codes.get(b.id) || null,
          name: b.name,
          phone: b.phone,
          email: b.email,
          isActive: b.isActive,
          orders: b._count.orders,
          addresses: b._count.addresses,
          createdAt: b.createdAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/buyers/:id */
  static async getBuyer(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'buyers.read')) return;
      const id = String(req.params.id || '');
      const lane = requestDataLane(req as any);
      const buyer = await prisma.buyer.findUnique({
        where: { id },
        include: {
          _count: { select: { orders: true, addresses: true, reviews: true } },
          orders: {
            orderBy: { createdAt: 'desc' },
            take: 20,
            select: {
              id: true,
              status: true,
              customerName: true,
              totalUsd: true,
              codAmountIqd: true,
              paymentMethod: true,
              paymentStatus: true,
              sellerId: true,
              createdAt: true
            }
          }
        }
      });
      if (!buyer || String((buyer as any).dataLane || 'PUBLIC') !== lane || (!buyer.isActive && buyer.name === 'Deleted')) {
        return res.status(404).json({ error: 'Buyer not found', errorKey: 'err_buyer_not_found' });
      }

      const publicRows = await prisma.$queryRawUnsafe<{ publicId: string | null }[]>(
        `SELECT "publicId" FROM buyers WHERE id = $1 LIMIT 1`,
        buyer.id
      );

      res.json({
        status: 'ok',
        buyer: {
          id: buyer.id,
          publicId: publicRows[0]?.publicId ?? null,
          name: buyer.name,
          phone: buyer.phone,
          email: buyer.email,
          isActive: buyer.isActive,
          createdAt: buyer.createdAt,
          counts: buyer._count,
          recentOrders: buyer.orders.map((o) => ({
            id: o.id,
            status: o.status,
            totalIqd: orderTotalIqd(o),
            paymentMethod: o.paymentMethod,
            paymentStatus: o.paymentStatus,
            sellerId: o.sellerId,
            createdAt: o.createdAt
          }))
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/buyers/:id/active */
  static async setBuyerActive(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'buyers.write')) return;
      const id = String(req.params.id || '');
      const isActive = !!req.body?.isActive;
      const reason = req.body?.reason != null ? String(req.body.reason).trim().slice(0, 500) : null;
      const buyer = await prisma.buyer.findUnique({ where: { id } });
      if (!buyer) return res.status(404).json({ error: 'Buyer not found', errorKey: 'err_buyer_not_found' });

      await prisma.buyer.update({ where: { id }, data: { isActive } });
      if (!isActive && reason) {
        await prisma.setting.upsert({
          where: { key: `platform:buyerBan:${id}` },
          create: { key: `platform:buyerBan:${id}`, value: reason },
          update: { value: reason }
        });
      }
      await writePlatformAudit(req, isActive ? 'buyer.activate' : 'buyer.ban', 'Buyer', id, { reason });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/supplier-applications/:id/provision */
  static async provisionFromApplication(req: Request, res: Response) {
    try {
      if (!requirePlatformOwner(req, res)) return;
      const id = String(req.params.id || '');
      const app = await (prisma as any).supplierApplication.findUnique({ where: { id } });
      if (!app) return res.status(404).json({ error: 'Application not found' });

      const ownerEmail = String(req.body?.ownerEmail || app.email || '').trim().toLowerCase();
      const ownerPassword = String(req.body?.ownerPassword || '');
      const ownerName = String(req.body?.ownerName || app.contactName || 'Owner').trim() || 'Owner';
      const { parseSupplierSignupType, isSupplierSignupType, DEFAULT_NEW_SELLER_TYPE } =
        await import('../services/sellerBusinessTypes.js');
      const fromApp = String(app.businessType || '').trim().toUpperCase();
      const businessTypeRaw = String(
        req.body?.businessType || (isSupplierSignupType(fromApp) ? fromApp : DEFAULT_NEW_SELLER_TYPE)
      )
        .trim()
        .toUpperCase();
      if (!isSupplierSignupType(businessTypeRaw)) {
        return res.status(400).json({
          error: 'Provision type must be wholesaler or divider (not retail)',
          errorKey: 'err_supplier_type_retail_blocked'
        });
      }
      const businessType = parseSupplierSignupType(businessTypeRaw);

      if (!ownerEmail || ownerPassword.length < 6) {
        return res.status(400).json({
          error: 'ownerEmail and ownerPassword (min 6) required',
          errorKey: 'err_validation'
        });
      }

      const name = String(app.businessName || '').trim();
      if (!name) return res.status(400).json({ error: 'Application missing business name' });

      const existing = await prisma.seller.findUnique({ where: { name } });
      if (existing) {
        return res.status(400).json({
          error: 'Seller name already exists. Rename business or link manually',
          errorKey: 'err_seller_name_exists',
          sellerId: existing.id
        });
      }
      const taken = await prisma.sellerStaff.findUnique({ where: { email: ownerEmail } });

      const org = await prisma.seller.create({
        data: {
          name,
          phone: String(app.phone || '07700000000'),
          businessType,
          isActive: true
        }
      });
      const user = taken
        ? taken
        : await prisma.sellerStaff.create({
            data: {
              email: ownerEmail,
              passwordHash: await bcrypt.hash(ownerPassword, 10),
              name: ownerName,
              role: 'SUPER_ADMIN',
              sellerId: org.id,
              isActive: true
            }
          });
      await ensureStaffStore(user.id, org.id, 'OWNER');
      if (!user.sellerId) await applyActiveStore(user.id, org.id);

      const adminNote = req.body?.adminNote != null
        ? String(req.body.adminNote).trim().slice(0, 2000)
        : `Provisioned seller ${org.id}`;
      await (prisma as any).supplierApplication.update({
        where: { id },
        data: { status: 'APPROVED', adminNote, updatedAt: new Date() }
      });

      await writePlatformAudit(req, 'application.provision', 'SupplierApplication', id, {
        sellerId: org.id,
        ownerId: user.id
      });
      try {
        const { writeSellerForensic } = await import('../services/sellerForensic.js');
        await writeSellerForensic({
          sellerId: org.id,
          action: 'SELLER_REGISTER',
          req,
          operatorId: String((req as any).user?.id || '') || null,
          sellerStaffId: user.id,
          metadata: {
            source: 'platform.provisionApplication',
            applicationId: id,
            businessType
          }
        });
      } catch { /* ignore */ }

      res.json({
        status: 'ok',
        organization: { id: org.id, name: org.name },
        owner: { id: user.id, email: user.email }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/queues */
  static async queues(_req: Request, res: Response) {
    try {
      const since3d = new Date(Date.now() - 3 * 24 * 60 * 60 * 1000);
      const [
        stuckPayment,
        undelivered,
        pendingApps,
        pendingKyc,
        releasableSettlements,
        pendingPayouts,
        returnOrders,
        openInquiries
      ] = await Promise.all([
        prisma.order.count({
          where: {
            status: 'AWAITING_PAYMENT',
            paymentStatus: { in: ['PENDING', 'PROCESSING', 'FAILED'] }
          }
        }),
        prisma.order.count({
          where: {
            status: { in: ['PROCESSING', 'DISPATCHED'] },
            createdAt: { lte: since3d }
          }
        }),
        (prisma as any).supplierApplication.count({
          where: { status: { in: ['PENDING', 'REVIEWING'] } }
        }),
        prisma.seller.count({ where: { verificationStatus: 'PENDING_REVIEW' } }),
        (prisma as any).orderSettlement.count({ where: { status: 'RELEASABLE' } }),
        (prisma as any).payoutRequest.count({ where: { status: { in: ['PENDING', 'PROCESSING'] } } }),
        prisma.order.count({ where: { status: { in: ['RETURNED', 'FAILED'] } } }),
        (prisma as any).inquiry.count({ where: { status: { in: ['OPEN', 'PENDING', 'NEW'] } } }).catch(() => 0)
      ]);

      res.json({
        status: 'ok',
        queues: {
          stuckPayment,
          undelivered,
          pendingApps,
          pendingKyc,
          releasableSettlements,
          pendingPayouts,
          returnOrders,
          openInquiries
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/organizations/:id/risk */
  static async sellerRisk(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const seller = await prisma.seller.findUnique({ where: { id } });
      if (!seller) return res.status(404).json({ error: 'Seller not found' });

      const [total, cancelledLike, delivered, reviews] = await Promise.all([
        prisma.order.count({ where: { sellerId: id } }),
        prisma.order.count({ where: { sellerId: id, status: { in: ['FAILED', 'RETURNED'] } } }),
        prisma.order.count({ where: { sellerId: id, status: 'DELIVERED' } }),
        (prisma as any).sellerReview.aggregate({
          where: { sellerId: id },
          _avg: { rating: true },
          _count: { _all: true }
        }).catch(() => ({ _avg: { rating: null }, _count: { _all: 0 } }))
      ]);

      const cancelRate = total > 0 ? cancelledLike / total : 0;
      res.json({
        status: 'ok',
        risk: {
          ordersTotal: total,
          cancelledOrReturned: cancelledLike,
          delivered,
          cancelRate,
          ratingAvg: reviews._avg?.rating != null ? Number(reviews._avg.rating) : null,
          ratingCount: reviews._count?._all || 0
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/inquiries */
  static async listInquiries(req: Request, res: Response) {
    try {
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const sellerId = String(req.query.sellerId || '').trim();
      const where: any = {};
      if (sellerId) where.sellerId = sellerId;

      const [total, rows] = await Promise.all([
        (prisma as any).inquiry.count({ where }),
        (prisma as any).inquiry.findMany({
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
          sellerId: r.sellerId,
          sellerName: r.seller?.name || null,
          buyerId: r.buyerId,
          productId: r.productId,
          qty: r.qty,
          city: r.city,
          message: r.message,
          status: r.status,
          createdAt: r.createdAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/products/:id/hide */
  static async hideProduct(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const id = await resolveProductId(String(req.params.id || ''));
      if (!id) return res.status(404).json({ error: 'Product not found' });
      const hide = req.body?.hide !== false;
      const product = await prisma.product.findUnique({ where: { id } });
      if (!product) return res.status(404).json({ error: 'Product not found' });
      await prisma.product.update({
        where: { id },
        data: { isAvailable: !hide }
      });
      await writePlatformAudit(req, hide ? 'product.hide' : 'product.unhide', 'Product', id, {
        sellerId: (product as any).sellerId
      });
      res.json({ status: 'ok', isAvailable: !hide });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/products — light moderation search (any platform operator may read) */
  static async listProducts(req: Request, res: Response) {
    try {
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const q = String(req.query.q || '').trim();
      const sellerId = String(req.query.sellerId || '').trim();
      const lane = requestDataLane(req as any);
      // Moderation sees all lane products (including DRAFT/REJECTED sellers); not buyer catalog.
      const where: any = {
        AND: [{ seller: { is: { dataLane: lane } } }]
      };
      if (sellerId) where.sellerId = sellerId;
      if (q) {
        where.OR = [
          { nameEn: { contains: q, mode: 'insensitive' } },
          { nameCkb: { contains: q, mode: 'insensitive' } },
          { brand: { contains: q, mode: 'insensitive' } }
        ];
      }
      const [total, rows] = await Promise.all([
        prisma.product.count({ where }),
        prisma.product.findMany({
          where,
          orderBy: { updatedAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          select: {
            id: true,
            nameEn: true,
            nameCkb: true,
            brand: true,
            isAvailable: true,
            sellerId: true,
            updatedAt: true,
            seller: { select: { name: true } },
            variants: { select: { sku: true }, take: 1, orderBy: { createdAt: 'asc' as const } }
          } as any
        })
      ]);
      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((p: any) => ({
          id: publicProductId(p),
          sku: publicProductId(p),
          nameEn: p.nameEn,
          nameCkb: p.nameCkb,
          brand: p.brand,
          isAvailable: p.isAvailable,
          sellerId: p.sellerId,
          sellerName: p.seller?.name || null,
          updatedAt: p.updatedAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/organizations/:id/ops-summary */
  static async organizationOpsSummary(req: Request, res: Response) {
    try {
      const sellerId = String(req.params.id || '');
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Organization not found' });

      const startOfDay = new Date();
      startOfDay.setHours(0, 0, 0, 0);
      const openStatuses = ['PENDING', 'PROCESSING', 'DISPATCHED', 'AWAITING_PAYMENT'];

      const [
        ordersToday,
        ordersTodayRows,
        pending,
        processing,
        dispatched,
        awaitingPayment,
        openInquiries,
        lowStock,
        staffActive,
        heldSettlements,
        releasableSettlements,
        lastOrder
      ] = await Promise.all([
        prisma.order.count({ where: { sellerId, createdAt: { gte: startOfDay } } }),
        prisma.order.findMany({
          where: { sellerId, createdAt: { gte: startOfDay } },
          select: { codAmountIqd: true, totalUsd: true }
        }),
        prisma.order.count({ where: { sellerId, status: 'PENDING' } }),
        prisma.order.count({ where: { sellerId, status: 'PROCESSING' } }),
        prisma.order.count({ where: { sellerId, status: 'DISPATCHED' } }),
        prisma.order.count({ where: { sellerId, status: 'AWAITING_PAYMENT' } }),
        (prisma as any).inquiry.count({
          where: { sellerId, status: 'OPEN' }
        }),
        prisma.productVariant.count({
          where: {
            product: { sellerId },
            stock: { lte: 5 },
            isAvailable: true
          }
        }),
        prisma.sellerStaff.count({
          where: { sellerId, status: 'ACTIVE' }
        }),
        (prisma as any).orderSettlement.count({ where: { sellerId, status: 'HELD' } }),
        (prisma as any).orderSettlement.count({
          where: { sellerId, status: 'RELEASABLE' }
        }),
        prisma.order.findFirst({
          where: { sellerId },
          orderBy: { createdAt: 'desc' },
          select: { createdAt: true }
        })
      ]);

      const gmvToday = ordersTodayRows.reduce((s, o) => s + orderTotalIqd(o), 0);

      res.json({
        status: 'ok',
        summary: {
          sellerId,
          ordersToday,
          gmvTodayIqd: gmvToday,
          pending,
          processing,
          dispatched,
          awaitingPayment,
          openActionOrders: pending + processing + dispatched + awaitingPayment,
          openInquiries,
          lowStockSkus: lowStock,
          staffActive,
          heldSettlements,
          releasableSettlements,
          lastOrderAt: lastOrder?.createdAt || null,
          openStatuses
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/organizations/:id/store-settings — safe public/ops keys only */
  static async organizationStoreSettings(req: Request, res: Response) {
    try {
      const sellerId = String(req.params.id || '');
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Organization not found' });

      const shortKeys = [
        'companyName',
        'companyLogo',
        'sysStorePaused',
        'sysSupportPhone',
        'sysSupportWhatsapp',
        'storeBranches'
      ];
      const keys = shortKeys.map((k) => `seller:${sellerId}:${k}`);
      const rows = await prisma.setting.findMany({ where: { key: { in: keys } } });
      const settings: Record<string, string> = {};
      for (const r of rows) {
        const short = r.key.replace(`seller:${sellerId}:`, '');
        settings[short] = r.value;
      }

      res.json({
        status: 'ok',
        sellerId,
        name: seller.name,
        phone: seller.phone,
        isActive: seller.isActive,
        settings
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/organizations/:id/tenant-audit — seller staff AuditLog */
  static async organizationTenantAudit(req: Request, res: Response) {
    try {
      const sellerId = String(req.params.id || '');
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Organization not found' });

      const where = { sellerStaff: { sellerId } };
      const [total, rows] = await Promise.all([
        prisma.auditLog.count({ where }),
        prisma.auditLog.findMany({
          where,
          orderBy: { timestamp: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: {
            sellerStaff: { select: { id: true, email: true, name: true, role: true } }
          }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((r) => ({
          id: r.id,
          action: r.action,
          metadata: r.metadata,
          ipAddress: r.ipAddress,
          timestamp: r.timestamp,
          staffId: r.sellerStaffId,
          staffEmail: r.sellerStaff?.email || null,
          staffName: r.sellerStaff?.name || null,
          staffRole: r.sellerStaff?.role || null
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET/POST platform settings (global keys) */
  static async getSettings(_req: Request, res: Response) {
    try {
      const keys = [
        'platform:defaultFeePercent',
        'platform:minBuyerAppVersion',
        'platform:minSupplierAppVersion',
        'platform:minAdminAppVersion',
        'platform:storefrontChrome'
      ];
      const rows = await prisma.setting.findMany({ where: { key: { in: keys } } });
      const map: Record<string, string> = {};
      for (const r of rows) map[r.key.replace(/^platform:/, '')] = r.value;
      res.json({ status: 'ok', settings: map });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async saveSettings(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'settings.write')) return;
      if (!requirePlatformOwner(req, res)) return;
      const body = req.body?.settings && typeof req.body.settings === 'object' ? req.body.settings : req.body;
      const allowed = new Set([
        'defaultFeePercent',
        'minBuyerAppVersion',
        'minSupplierAppVersion',
        'minAdminAppVersion',
        'storefrontChrome'
      ]);
      const saved: string[] = [];
      for (const [k, v] of Object.entries(body || {})) {
        if (!allowed.has(k)) continue;
        const key = `platform:${k}`;
        const value = String(v ?? '');
        await prisma.setting.upsert({
          where: { key },
          create: { key, value },
          update: { value }
        });
        saved.push(k);
      }
      await writePlatformAudit(req, 'platform.settings', 'Setting', null, { saved });
      res.json({ status: 'ok', saved });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/health-ops */
  static async healthOps(_req: Request, res: Response) {
    try {
      const [orderCount24h, failedPayments, pendingPayouts] = await Promise.all([
        prisma.order.count({
          where: { createdAt: { gte: new Date(Date.now() - 24 * 60 * 60 * 1000) } }
        }),
        prisma.order.count({
          where: { paymentStatus: { in: ['FAILED', 'EXCEPTION'] } }
        }),
        (prisma as any).payoutRequest.count({ where: { status: 'PENDING' } })
      ]);

      res.json({
        status: 'ok',
        health: {
          ordersLast24h: orderCount24h,
          failedOrExceptionPayments: failedPayments,
          pendingPayouts,
          settlementJob: {
            lastAt: lastSettlementJobAt,
            lastResult: lastSettlementJobResult
          },
          gemini: (await import('../services/geminiClient.js')).geminiPublicStatus(),
          serverTime: new Date().toISOString()
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/audit-logs/export — CSV */
  static async exportAuditLogs(req: Request, res: Response) {
    try {
      if (!requirePlatformOwner(req, res)) return;
      const action = String(req.query.action || '').trim();
      const actorId = String(req.query.actorId || '').trim();
      const where: any = {};
      if (action) where.action = { contains: action };
      if (actorId) where.actorId = actorId;

      const rows = await prisma.platformAuditLog.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: 5000,
        include: { actor: { select: { email: true, name: true } } }
      });

      const esc = (v: any) => `"${String(v ?? '').replace(/"/g, '""')}"`;
      const lines = [
        'createdAt,action,targetType,targetId,actorEmail,actorName,ip'
      ];
      for (const r of rows) {
        lines.push(
          [
            esc(r.createdAt.toISOString()),
            esc(r.action),
            esc(r.targetType),
            esc(r.targetId),
            esc(r.actor?.email),
            esc(r.actor?.name),
            esc(r.ip)
          ].join(',')
        );
      }
      res.setHeader('Content-Type', 'text/csv; charset=utf-8');
      res.setHeader('Content-Disposition', 'attachment; filename="platform-audit.csv"');
      res.send(lines.join('\n'));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Resolve or create the platform-owned dropship seller catalog owner. */
  static async resolveDropshipSellerId(preferred?: string | null): Promise<string> {
    const want = String(preferred || '').trim();
    if (want) {
      const row = await prisma.seller.findUnique({ where: { id: want }, select: { id: true } });
      if (row) return row.id;
    }
    const existing = await prisma.seller.findFirst({
      where: { name: 'Lani Dropship' },
      select: { id: true }
    });
    if (existing) return existing.id;
    const created = await prisma.seller.create({
      data: {
        name: 'Lani Dropship',
        businessType: 'JWMLA_SELLER',
        phone: '07000000000',
        isActive: true
      } as any
    });
    return created.id;
  }

  /** GET /api/platform/dropship/products */
  static async listDropshipProducts(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 40));
      const q = String(req.query.q || '').trim();
      const where: any = { fulfillmentMode: 'DROPSHIP' };
      if (q) {
        where.OR = [
          { nameEn: { contains: q, mode: 'insensitive' } },
          { nameCkb: { contains: q, mode: 'insensitive' } },
          { sourceExternalId: { contains: q, mode: 'insensitive' } },
          { sourceUrl: { contains: q, mode: 'insensitive' } }
        ];
      }
      const [total, rows] = await Promise.all([
        (prisma as any).product.count({ where }),
        (prisma as any).product.findMany({
          where,
          orderBy: { updatedAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: {
            seller: { select: { id: true, name: true } },
            variants: { orderBy: { createdAt: 'asc' }, take: 3 }
          }
        })
      ]);
      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        items: rows.map((p: any) => ({
          id: publicProductId(p),
          sku: publicProductId(p),
          nameEn: p.nameEn,
          nameCkb: p.nameCkb,
          nameAr: p.nameAr,
          brand: p.brand,
          isAvailable: p.isAvailable,
          retailPrice: (() => {
            const v = Array.isArray(p.variants) && p.variants[0];
            return v?.retailPrice != null
              ? Number(v.retailPrice)
              : p.salePrice != null
                ? Number(p.salePrice)
                : null;
          })(),
          fulfillmentMode: p.fulfillmentMode,
          sourceStore: p.sourceStore,
          sourceUrl: p.sourceUrl,
          sourceExternalId: p.sourceExternalId,
          sourceCostIqd: p.sourceCostIqd != null ? Number(p.sourceCostIqd) : null,
          dropshipStatus: p.dropshipStatus || 'READY',
          sellerId: p.sellerId,
          sellerName: p.seller?.name || null,
          image: p.image,
          updatedAt: p.updatedAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/import */
  static async importDropshipDraft(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const url = String(req.body?.url || req.body?.sourceUrl || '').trim();
      if (!url) {
        return res.status(400).json({ error: 'url required', errorKey: 'err_validation' });
      }
      const { importDropshipDraft } = await import('../services/dropship/importDraft.js');
      const draft = await importDropshipDraft(url);
      res.json({ status: 'ok', draft });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/explore — Gemini search Amazon/eBay/Ali… */
  static async exploreDropship(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const query = String(req.body?.query || req.query?.q || '').trim();
      const store = String(req.body?.store || req.query?.store || '').trim();
      const { exploreMarketplaceProducts, supportedExploreStores } = await import(
        '../services/dropship/explore.js'
      );
      const result = await exploreMarketplaceProducts({
        query,
        store: store || null,
        limit: Number(req.body?.limit) || 8
      });
      res.json({
        status: 'ok',
        ...result,
        stores: supportedExploreStores()
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/import-ai — scrape + Gemini en/ckb/ar copy */
  static async importDropshipAi(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const url = String(req.body?.url || req.body?.sourceUrl || '').trim();
      if (!url) {
        return res.status(400).json({ error: 'url required', errorKey: 'err_validation' });
      }
      const { importDropshipWithAi } = await import('../services/dropship/explore.js');
      const rate = Number(ENV.BAZAAR_USD_IQD_RATE) || 1475;
      const result = await importDropshipWithAi(url, { usdIqdRate: rate });
      res.json({ status: 'ok', ...result });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /**
   * POST /api/platform/dropship/add-from-url
   * One shot: import URL → Gemini localize → create DROPSHIP product.
   */
  static async addDropshipFromUrl(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const url = String(req.body?.url || req.body?.sourceUrl || '').trim();
      if (!url) {
        return res.status(400).json({ error: 'url required', errorKey: 'err_validation' });
      }
      const { importDropshipWithAi } = await import('../services/dropship/explore.js');
      const { packSummaryLocales } = await import('../services/productI18n.js');
      const rate = Number(ENV.BAZAAR_USD_IQD_RATE) || 1475;
      const ai = await importDropshipWithAi(url, { usdIqdRate: rate });
      const retailPrice =
        Math.max(
          0,
          Math.round(
            Number(req.body?.retailPriceIqd ?? req.body?.retailPrice) ||
            ai.suggestedPriceIqd ||
            0
          )
        ) || Math.max(1000, Math.round((ai.sourceCostIqd || 0) * 1.25));
      if (retailPrice <= 0) {
        return res.status(400).json({
          error: 'Could not infer a sell price. Set retailPriceIqd',
          errorKey: 'err_validation',
          draft: ai
        });
      }

      const { normalizeDropshipProductFields } = await import('../services/dropship/importDraft.js');
      const drop = normalizeDropshipProductFields({
        fulfillmentMode: 'DROPSHIP',
        sourceStore: req.body?.sourceStore || ai.draft.store,
        sourceUrl: ai.draft.url,
        sourceExternalId: ai.draft.externalId,
        sourceCurrency: ai.draft.currency,
        sourceCostIqd: req.body?.sourceCostIqd ?? ai.sourceCostIqd,
        dropshipStatus: 'READY'
      });
      const sellerId = await PlatformOpsController.resolveDropshipSellerId(req.body?.sellerId);
      const sku = `DS-${Date.now().toString(36).toUpperCase()}`;
      const summary = packSummaryLocales({
        en: ai.localized.summaryEn,
        ckb: ai.localized.summaryCkb,
        ar: ai.localized.summaryAr
      });
      const product = await (prisma as any).$transaction(async (tx: any) => {
        const gallery = Array.isArray(ai.draft.imageUrls)
          ? ai.draft.imageUrls.filter((u: string) => /^https?:\/\//i.test(u)).slice(0, 8)
          : [];
        if (ai.draft.imageUrl && !gallery.includes(ai.draft.imageUrl)) {
          gallery.unshift(ai.draft.imageUrl);
        }
        const created = await tx.product.create({
          data: {
            nameEn: ai.localized.nameEn,
            nameCkb: ai.localized.nameCkb,
            nameAr: ai.localized.nameAr,
            category: ai.localized.category || 'Dropship',
            brand: ai.localized.brand || 'Dropship',
            summary,
            productModel: ai.localized.searchAliases || null,
            salePrice: retailPrice,
            listPrice: retailPrice,
            priceTiers: [{ moq: 1, price: retailPrice }],
            isAvailable: true,
            sellerId,
            image: gallery[0] || ai.draft.imageUrl || null,
            images: gallery.length ? gallery : undefined,
            videoUrl: ai.draft.videoUrl || null,
            ...drop
          }
        });
        await tx.productVariant.create({
          data: {
            productId: created.id,
            sku,
            attributes: {},
            retailPrice,
            wholesalePrice: retailPrice,
            dividerPrice: retailPrice,
            stock: 99999,
            stockReserved: 0,
            isAvailable: true
          }
        });
        return created;
      });
      try {
        const { refreshProductSearchFields } = await import('../services/searchIndex.js');
        void refreshProductSearchFields(product.id);
      } catch { /* optional */ }
      await writePlatformAudit(req, 'dropship.product.add_from_url', 'Product', product.id, {
        url: ai.draft.url,
        store: drop.sourceStore
      });
      res.json({
        status: 'ok',
        product: { id: product.id, sellerId, retailPrice },
        localized: ai.localized,
        draft: ai.draft
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/products — platform-only catalog create */
  static async createDropshipProduct(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const name = String(req.body?.name || req.body?.nameEn || req.body?.nameCkb || '').trim();
      const retailPrice = Math.max(0, Math.round(Number(req.body?.retailPriceIqd ?? req.body?.retailPrice) || 0));
      if (!name) {
        return res.status(400).json({ error: 'name required', errorKey: 'err_validation' });
      }
      if (retailPrice <= 0) {
        return res.status(400).json({ error: 'retailPriceIqd required', errorKey: 'err_validation' });
      }
      const { normalizeDropshipProductFields } = await import('../services/dropship/importDraft.js');
      const drop = normalizeDropshipProductFields({
        ...req.body,
        fulfillmentMode: 'DROPSHIP'
      });
      if (drop.fulfillmentMode !== 'DROPSHIP') {
        return res.status(400).json({ error: 'Invalid dropship fields', errorKey: 'err_validation' });
      }
      const sellerId = await PlatformOpsController.resolveDropshipSellerId(req.body?.sellerId);
      const sku = `DS-${Date.now().toString(36).toUpperCase()}`;
      let brand = String(req.body?.brand || 'Dropship').trim() || 'Dropship';
      let category = String(req.body?.category || 'Dropship').trim() || 'Dropship';
      let nameEn = name;
      let nameCkb = String(req.body?.nameCkb || name).trim();
      let nameAr = String(req.body?.nameAr || name).trim();
      let summary = String(req.body?.description || req.body?.summary || '').trim() || null;
      let productModel: string | null = String(req.body?.searchAliases || '').trim() || null;

      const wantAi = req.body?.autoLocalize !== false && req.body?.autoLocalize !== 'false';
      if (wantAi) {
        try {
          const { localizeProductCopy, packSummaryLocales } = await import(
            '../services/productI18n.js'
          );
          const loc = await localizeProductCopy(
            {
              name,
              nameEn: req.body?.nameEn,
              nameCkb: req.body?.nameCkb,
              nameAr: req.body?.nameAr,
              summary: req.body?.summary || req.body?.description,
              brand,
              category
            },
            { force: true }
          );
          nameEn = loc.nameEn;
          nameCkb = loc.nameCkb;
          nameAr = loc.nameAr;
          summary = packSummaryLocales({
            en: loc.summaryEn,
            ckb: loc.summaryCkb,
            ar: loc.summaryAr
          });
          productModel = loc.searchAliases || productModel;
        } catch (err: any) {
          console.warn('[dropship] auto localize failed', err?.message || err);
        }
      }

      const product = await (prisma as any).$transaction(async (tx: any) => {
        const created = await tx.product.create({
          data: {
            nameEn,
            nameCkb,
            nameAr,
            category,
            brand,
            summary,
            productModel,
            salePrice: retailPrice,
            listPrice: retailPrice,
            priceTiers: [{ moq: 1, price: retailPrice }],
            isAvailable: req.body?.isAvailable === false ? false : true,
            sellerId,
            image: String(req.body?.image || '').trim() || null,
            ...drop
          }
        });
        await tx.productVariant.create({
          data: {
            productId: created.id,
            sku,
            attributes: {},
            retailPrice,
            wholesalePrice: retailPrice,
            dividerPrice: retailPrice,
            stock: 99999,
            stockReserved: 0,
            isAvailable: true
          }
        });
        return created;
      });
      await writePlatformAudit(req, 'dropship.product.create', 'Product', product.id, {
        sourceStore: drop.sourceStore,
        sellerId
      });
      try {
        const { refreshProductSearchFields } = await import('../services/searchIndex.js');
        void refreshProductSearchFields(product.id);
      } catch { /* optional */ }
      res.json({ status: 'ok', product: { id: product.id, sellerId } });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** PUT /api/platform/dropship/products/:id */
  static async updateDropshipProduct(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const id = String(req.params.id || '');
      const existing = await (prisma as any).product.findUnique({ where: { id } });
      if (!existing) return res.status(404).json({ error: 'Product not found' });
      const { normalizeDropshipProductFields } = await import('../services/dropship/importDraft.js');
      const drop = normalizeDropshipProductFields({
        ...req.body,
        fulfillmentMode: req.body?.fulfillmentMode || existing.fulfillmentMode || 'DROPSHIP'
      });
      const data: any = { ...drop };
      if (req.body?.name || req.body?.nameEn) {
        const name = String(req.body?.name || req.body?.nameEn || '').trim();
        if (name) {
          data.nameEn = name;
          if (req.body?.nameCkb !== undefined) data.nameCkb = String(req.body.nameCkb || name).trim();
          if (req.body?.nameAr !== undefined) data.nameAr = String(req.body.nameAr || name).trim();
        }
      }
      if (req.body?.retailPriceIqd != null || req.body?.retailPrice != null) {
        const retailPrice = Math.max(0, Math.round(Number(req.body?.retailPriceIqd ?? req.body?.retailPrice) || 0));
        if (retailPrice > 0) {
          data.salePrice = retailPrice;
          data.listPrice = retailPrice;
          data.priceTiers = [{ moq: 1, price: retailPrice }];
        }
      }
      if (req.body?.isAvailable !== undefined) {
        data.isAvailable = req.body.isAvailable !== false && req.body.isAvailable !== 'false';
      }
      if (req.body?.brand !== undefined) data.brand = String(req.body.brand || '').trim() || 'Dropship';
      if (req.body?.sellerId) {
        data.sellerId = await PlatformOpsController.resolveDropshipSellerId(req.body.sellerId);
      }
      const updated = await (prisma as any).product.update({ where: { id }, data });
      if (data.salePrice != null) {
        await (prisma as any).productVariant.updateMany({
          where: { productId: id },
          data: {
            retailPrice: data.salePrice,
            wholesalePrice: data.salePrice,
            dividerPrice: data.salePrice
          }
        });
      }
      await writePlatformAudit(req, 'dropship.product.update', 'Product', id, {
        dropshipStatus: updated.dropshipStatus
      });
      res.json({ status: 'ok', product: { id: updated.id } });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** GET /api/platform/dropship/jobs */
  static async listDropshipJobs(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.read')) return;
      const status = String(req.query.status || '').trim().toUpperCase();
      const where: any = {};
      if (status) where.status = status;
      const items = await (prisma as any).dropshipFulfillment.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: 150,
        include: {
          order: { select: { id: true, customerName: true, phone: true, status: true, paymentStatus: true } },
          product: { select: { id: true, nameEn: true, nameCkb: true, sourceStore: true } }
        }
      });
      res.json({ status: 'ok', items });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/jobs/:id/retry — re-queue failed job and process now */
  static async retryDropshipJob(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.write')) return;
      const id = String(req.params.id || '');
      const job = await (prisma as any).dropshipFulfillment.findUnique({ where: { id } });
      if (!job) return res.status(404).json({ error: 'Job not found' });
      await (prisma as any).dropshipFulfillment.update({
        where: { id },
        data: { status: 'QUEUED', lastError: null }
      });
      const { processDropshipQueue } = await import('../services/dropship/fulfillment.js');
      await processDropshipQueue(5);
      const fresh = await (prisma as any).dropshipFulfillment.findUnique({ where: { id } });
      await writePlatformAudit(req, 'dropship.job.retry', 'DropshipFulfillment', id, {
        status: fresh?.status
      });
      res.json({ status: 'ok', job: fresh });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/process — kick the worker once */
  static async processDropshipQueueNow(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'orders.write')) return;
      const { processDropshipQueue } = await import('../services/dropship/fulfillment.js');
      const n = await processDropshipQueue(30);
      res.json({ status: 'ok', processed: n });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/dropship/repair-titles-bulk — set titles by remirrored image ASIN (one updateMany per ASIN). */
  static async repairDropshipTitlesBulk(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'catalog.write')) return;
      const dryRun = req.body?.dryRun === true || req.body?.dryRun === 'true';
      const raw = req.body?.titles;
      if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
        return res.status(400).json({ error: 'titles object required (ASIN -> title)' });
      }
      const titles = new Map<string, string>();
      for (const [k, v] of Object.entries(raw)) {
        const asin = String(k || '').trim().toUpperCase();
        const title = String(v || '').trim();
        if (/^[A-Z0-9]{10}$/.test(asin) && title) titles.set(asin, title);
      }
      if (!titles.size) {
        return res.status(400).json({ error: 'no valid ASIN titles in body' });
      }

      const perAsin: Record<string, { matched: number; updated: number }> = {};
      let totalMatched = 0;
      let totalUpdated = 0;

      for (const [asin, title] of titles) {
        const needle = `amz-${asin.toLowerCase()}-`;
        const where: any = {
          fulfillmentMode: 'DROPSHIP',
          isAvailable: true,
          image: { contains: needle, mode: 'insensitive' },
        };
        const matched = await (prisma as any).product.count({ where });
        perAsin[asin] = { matched, updated: 0 };
        totalMatched += matched;
        if (!matched || dryRun) continue;

        const result = await (prisma as any).product.updateMany({
          where: { ...where, NOT: { nameEn: title } },
          data: { nameEn: title, nameCkb: title, nameAr: title },
        });
        const updated = Number(result?.count ?? 0);
        perAsin[asin].updated = updated;
        totalUpdated += updated;
      }

      if (!dryRun && totalUpdated > 0) {
        await writePlatformAudit(req, 'dropship.titles.bulk_repair', 'Product', 'dropship', {
          asins: titles.size,
          totalMatched,
          totalUpdated,
        });
      }

      res.json({
        status: 'ok',
        dryRun,
        asins: titles.size,
        totalMatched,
        totalUpdated,
        perAsin,
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/organizations/:id/store-settings */
  static async updateStoreSettings(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'settings.write')) return;
      const sellerId = String(req.params.id || '');
      const seller = await prisma.seller.findUnique({ where: { id: sellerId } });
      if (!seller) return res.status(404).json({ error: 'Organization not found', errorKey: 'err_seller_not_found' });
      const incoming = req.body?.settings;
      if (!incoming || typeof incoming !== 'object' || Array.isArray(incoming)) {
        return res.status(400).json({ error: 'Settings are required', errorKey: 'err_validation' });
      }
      const written: string[] = [];
      const bag = incoming as Record<string, unknown>;
      for (const key of STORE_SETTING_KEYS) {
        if (!Object.prototype.hasOwnProperty.call(bag, key)) continue;
        await writeStoreSetting(sellerId, key, clipText(bag[key], 2000));
        written.push(key);
      }
      if (req.body?.verified === true || req.body?.verified === false) {
        await applySellerFace(sellerId, { verified: req.body.verified });
      }
      await writePlatformAudit(req, 'organization.store_settings', 'Seller', sellerId, { written });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/people/profile — name, phone, photo, logo, and a new password. */
  static async updatePersonProfile(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'buyers.write')) return;
      const kind = String(req.body?.kind || '');
      const id = clipText(req.body?.id, 80);
      if (id.length < 8) {
        return res.status(400).json({ error: 'Person is required', errorKey: 'err_validation' });
      }
      const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>;
      const has = (key: string) => Object.prototype.hasOwnProperty.call(body, key);
      const password = clipText(body.password, 200);
      if (password && password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }

      if (kind === 'buyer') {
        const buyer = await prisma.buyer.findUnique({ where: { id } });
        if (!buyer) return res.status(404).json({ error: 'Buyer not found', errorKey: 'err_user_not_found' });
        const data: {
          name?: string;
          phone?: string | null;
          email?: string | null;
          avatarUrl?: string | null;
          passwordHash?: string;
        } = {};
        if (has('name')) {
          const name = clipText(body.name, 80);
          if (!name) return res.status(400).json({ error: 'Name is required', errorKey: 'err_validation' });
          data.name = name;
        }
        if (has('phone')) data.phone = clipText(body.phone, 32) || null;
        if (has('email')) data.email = clipText(body.email, 160).toLowerCase() || null;
        if (has('avatarUrl')) data.avatarUrl = cleanMedia(body.avatarUrl) || null;
        if (password) data.passwordHash = await bcrypt.hash(password, 10);
        await prisma.buyer.update({ where: { id }, data });
        await writePlatformAudit(req, 'buyer.profile', 'Buyer', id, {
          fields: Object.keys(data).filter((key) => key !== 'passwordHash'),
          passwordSet: Boolean(password),
        });
        return res.json({ status: 'ok' });
      }

      if (kind === 'seller_staff') {
        const staff = await prisma.sellerStaff.findUnique({ where: { id } });
        if (!staff) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
        const data: {
          name?: string;
          phoneNumber?: string | null;
          email?: string;
          avatarUrl?: string | null;
          passwordHash?: string;
        } = {};
        if (has('name')) {
          const name = clipText(body.name, 80);
          if (!name) return res.status(400).json({ error: 'Name is required', errorKey: 'err_validation' });
          data.name = name;
        }
        if (has('phone')) data.phoneNumber = clipText(body.phone, 32) || null;
        if (has('email')) {
          const email = clipText(body.email, 160).toLowerCase();
          if (!email.includes('@')) {
            return res.status(400).json({ error: 'Email is required', errorKey: 'err_validation' });
          }
          data.email = email;
        }
        if (has('avatarUrl')) data.avatarUrl = cleanMedia(body.avatarUrl) || null;
        if (password) data.passwordHash = await bcrypt.hash(password, 10);
        await prisma.sellerStaff.update({ where: { id }, data });
        if (staff.sellerId) await applySellerFace(staff.sellerId, body);
        await writePlatformAudit(req, 'staff.profile', 'SellerStaff', id, {
          fields: Object.keys(data).filter((key) => key !== 'passwordHash'),
          passwordSet: Boolean(password),
        });
        return res.json({ status: 'ok' });
      }

      if (kind === 'seller') {
        const seller = await prisma.seller.findUnique({ where: { id } });
        if (!seller) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });
        const data: { name?: string; phone?: string } = {};
        if (has('name')) {
          const name = clipText(body.name, 120);
          if (!name) return res.status(400).json({ error: 'Name is required', errorKey: 'err_validation' });
          const clash = await prisma.seller.findFirst({ where: { name, NOT: { id } } });
          if (clash) return res.status(400).json({ error: 'Seller name already exists', errorKey: 'err_seller_name_exists' });
          data.name = name;
        }
        if (has('phone')) {
          const phone = clipText(body.phone, 32);
          if (!phone) return res.status(400).json({ error: 'Phone is required', errorKey: 'err_validation' });
          data.phone = phone;
        }
        if (Object.keys(data).length) await prisma.seller.update({ where: { id }, data });
        if (data.name) await writeStoreSetting(id, 'companyName', data.name);
        await applySellerFace(id, body);
        await writePlatformAudit(req, 'seller.profile', 'Seller', id, { fields: Object.keys(data) });
        return res.json({ status: 'ok' });
      }

      return res.status(400).json({ error: 'Unknown person', errorKey: 'err_validation' });
    } catch (err: any) {
      if (err?.code === 'P2002') {
        return res.status(400).json({ error: 'That email or phone is already used', errorKey: 'err_email_in_use' });
      }
      res.status(500).json({ error: err.message });
    }
  }
}
