// File: server/src/modules/promotionsController.ts
import { Request, Response } from 'express';
import { prisma } from '../db.js';
import {
  activateMarketPlus,
  activeBuyerPlus,
  activePromotions,
  getMonetizationCatalog,
  markMembershipFailedOrExpired,
  markSellerMonetizationPaid,
  quotePromotion,
  resolveMarketPlusPlan,
  sellerWalletBalanceIqd,
  startSellerMonetizationPurchase,
  PROMO_KINDS
} from '../services/promotions.js';
import { getBuyerPaidStatus, getSellerPaidStatus } from '../services/entitlements.js';
import { peekDailyAbuseRemaining } from '../services/dailyAbuseService.js';
import { clientIp } from '../utils/ipLookup.js';
import { resolveStorefrontOrgId } from '../services/storefrontOrg.js';
import {
  credentialsFor,
  getProvider,
  isOnlineMethod,
  listPublicPaymentMethods,
  loadOrgSettingsMap,
  normalizePaymentMethod,
  paymentCallbackUrl
} from '../services/payments/index.js';
import { providerDemoEnabled } from '../services/payments/demoMode.js';
import { toIntegerIqd } from '../services/payments/iqd.js';
import { PaymentWebhookController } from './paymentWebhookController.js';
import { resolveProductId } from '../utils/productVariants.js';

/** Inquire open membership payments before a new checkout cancels them. */
async function settlePendingMembershipPurchases(buyerId: string) {
  const pending = await (prisma as any).membershipPurchase.findMany({
    where: { buyerId, paymentStatus: 'PENDING' }
  });
  for (const row of pending || []) {
    if (!isOnlineMethod(row.paymentMethod) || !row.externalPaymentId) continue;
    try {
      await PaymentWebhookController.confirmMembershipCapture(row);
    } catch {
      /* keep the row pending when the provider cannot be reached */
    }
  }
}

function sellerIdFrom(req: any): string {
  return String(req.user?.sellerId || req.sellerId || '').trim();
}

/** Shape a MembershipPurchase row for the storefront client. */
function publicPurchase(p: any) {
  const meta = (p?.paymentMeta as any) || {};
  const hasPayment = Boolean(p?.externalPaymentId || meta.payUrl || meta.qrCode);
  return {
    id: p.id,
    planId: p.planId,
    planDays: p.planDays,
    amountIqd: p.amountIqd,
    paymentMethod: p.paymentMethod,
    paymentStatus: p.paymentStatus,
    membershipId: p.membershipId || null,
    refundable: false,
    reservedUntil: p.reservedUntil || null,
    createdAt: p.createdAt,
    payment: hasPayment
      ? {
          provider: p.paymentMethod,
          paymentId: p.externalPaymentId,
          qrCode: meta.qrCode || null,
          payUrl: meta.payUrl || meta.personalAppLink || null,
          readableCode: meta.readableCode || null,
          personalAppLink: meta.personalAppLink || null,
          validUntil: meta.validUntil || p.reservedUntil || null
        }
      : null
  };
}

/** Shape a SellerMonetizationPurchase for the seller panel client. */
function publicSellerMonetizationPurchase(p: any) {
  const meta = (p?.paymentMeta as any) || {};
  const inAppCard = String(meta.mode || '').toUpperCase() === 'IN_APP_CARD';
  const hasPayment = Boolean(
    p?.externalPaymentId || meta.payUrl || meta.qrCode || inAppCard
  );
  return {
    id: p.id,
    skuType: p.skuType,
    skuId: p.skuId,
    productId: p.productId || null,
    categoryId: p.categoryId || null,
    amountIqd: p.amountIqd,
    durationHours: p.durationHours ?? null,
    paymentMethod: p.paymentMethod,
    paymentStatus: p.paymentStatus,
    promotionId: p.promotionId || null,
    reservedUntil: p.reservedUntil || null,
    createdAt: p.createdAt,
    payment: hasPayment
      ? {
          provider: p.paymentMethod,
          mode: meta.mode || null,
          paymentId: p.externalPaymentId,
          qrCode: meta.qrCode || null,
          payUrl: meta.payUrl || meta.personalAppLink || null,
          readableCode: meta.readableCode || null,
          personalAppLink: meta.personalAppLink || null,
          validUntil: meta.validUntil || p.reservedUntil || null
        }
      : null
  };
}

function normalizeSellerMonetizationMethod(raw: unknown): string {
  const m = String(raw || 'WALLET').toUpperCase();
  if (m === 'WALLET') return 'WALLET';
  if (isOnlineMethod(m)) return m;
  return 'WALLET';
}

export class PromotionsController {
  /** GET /api/storefront/monetization — public catalog prices + BNPL defaults */
  static async publicCatalog(_req: Request, res: Response) {
    try {
      const catalog = await getMonetizationCatalog();
      res.json(catalog);
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load monetization catalog' });
    }
  }

  /** GET /api/storefront/membership/plus — enriched with plans, payment methods, pending purchase */
  static async getPlus(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const catalog = await getMonetizationCatalog();
      const active = await activeBuyerPlus(buyerId);
      const membership = await (prisma as any).buyerMembership.findFirst({
        where: {
          buyerId,
          plan: { in: ['SHOP', 'PLUS', 'PRO'] },
          isActive: true,
        },
        orderBy: { endsAt: 'desc' },
      });
      const pendingPurchase = await (prisma as any).membershipPurchase.findFirst({
        where: { buyerId, paymentStatus: 'PENDING' },
        orderBy: { createdAt: 'desc' }
      });
      const sellerId = await resolveStorefrontOrgId();
      const paymentMethods = sellerId
        ? await listPublicPaymentMethods(sellerId)
        : [{ id: 'COD', label: 'Cash on delivery (COD)', type: 'cod' }];
      const firstPlan = catalog.marketPlus.plans[0];
      const paid = await getBuyerPaidStatus(buyerId);
      res.json({
        active,
        membership,
        refundable: false,
        benefits: catalog.marketPlus.benefits,
        plans: catalog.marketPlus.plans,
        paymentMethods,
        pendingPurchase: pendingPurchase ? publicPurchase(pendingPurchase) : null,
        paidStatus: paid,
        // Legacy fields — first (30-day) plan, kept for old clients.
        priceIqd: firstPlan?.priceIqd ?? catalog.marketPlus.priceIqd,
        days: firstPlan?.days ?? catalog.marketPlus.days
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load Plus' });
    }
  }

  /** POST /api/storefront/membership/plus { planId, paymentMethod } — never activates online until PAID */
  static async buyPlus(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required' });

      // Clear unfinished wallet attempts before picking a new plan/method.
      if (
        req.body?.cancelPendingOnly === true ||
        req.body?.cancelPendingOnly === 'true' ||
        req.body?.resetPayments === true ||
        req.body?.resetPayments === 'true'
      ) {
        await settlePendingMembershipPurchases(buyerId);
        const result = await (prisma as any).membershipPurchase.updateMany({
          where: { buyerId, paymentStatus: 'PENDING' },
          data: { paymentStatus: 'CANCELLED' },
        });
        return res.json({
          ok: true,
          cancelled: true,
          count: Number(result?.count || 0),
        });
      }

      const planId = String(req.body?.planId || '').trim();
      const paymentMethod = normalizePaymentMethod(req.body?.paymentMethod);
      const plan = await resolveMarketPlusPlan(planId || undefined);
      if (!plan) return res.status(400).json({ error: 'No Market Plus plan available' });

      // Renew is allowed — activateMarketPlus extends endsAt when already active.

      // A new checkout replaces an unfinished attempt. Ask the provider first so a
      // captured payment is not cancelled and then refused by markMembershipPaid.
      await settlePendingMembershipPurchases(buyerId);
      await (prisma as any).membershipPurchase.updateMany({
        where: { buyerId, paymentStatus: 'PENDING' },
        data: { paymentStatus: 'CANCELLED' },
      });

      if (paymentMethod === 'COD') {
        return res.status(400).json({
          error: 'Market Plus requires a real online payment.',
          errorKey: 'err_payment_unavailable',
        });
      }

      // Online method — use storefront org credentials, same as checkout.
      const sellerId = await resolveStorefrontOrgId();
      if (!sellerId) {
        return res.status(503).json({
          error: 'Storefront organization is not configured.',
          errorKey: 'err_storefront_org'
        });
      }
      const settings = await loadOrgSettingsMap(sellerId);
      const creds = credentialsFor(paymentMethod, settings);
      if (!creds) {
        return res.status(400).json({
          error: `${paymentMethod} is not available. Choose COD.`,
          errorKey: 'err_payment_unavailable'
        });
      }

      let purchase = await (prisma as any).membershipPurchase.create({
        data: {
          buyerId,
          planId: plan.id,
          planDays: plan.days,
          amountIqd: plan.priceIqd,
          paymentMethod,
          paymentStatus: 'PENDING',
          refundable: false,
          reservedUntil: new Date(Date.now() + 15 * 60 * 1000)
        }
      });

      try {
        const provider = getProvider(paymentMethod);
        const created = await provider.createPayment({
          orderId: purchase.id,
          amountIqd: plan.priceIqd,
          description: `Lani Plus #${purchase.id.slice(0, 8)}`,
          callbackUrl: paymentCallbackUrl(paymentMethod),
          credentials: creds
        });
        const externalId =
          paymentMethod === 'FASTPAY' || paymentMethod === 'ASIAPAY'
            ? purchase.id
            : created.externalPaymentId;
        purchase = await (prisma as any).membershipPurchase.update({
          where: { id: purchase.id },
          data: {
            externalPaymentId: externalId,
            reservedUntil: created.validUntil ? new Date(created.validUntil) : purchase.reservedUntil,
            paymentMeta: {
              provider: paymentMethod,
              qrCode: created.qrCode || null,
              payUrl: created.payUrl || null,
              readableCode: created.readableCode || null,
              personalAppLink: created.personalAppLink || null,
              validUntil: created.validUntil || null,
              providerPaymentId: created.externalPaymentId
            }
          }
        });
      } catch (payErr: any) {
        await (prisma as any).membershipPurchase
          .update({
            where: { id: purchase.id },
            data: {
              paymentStatus: 'FAILED',
              paymentMeta: { error: String(payErr?.message || 'Payment initiation failed') }
            }
          })
          .catch(() => null);
        return res.status(502).json({
          error: payErr?.message || 'Payment provider failed to start checkout.'
        });
      }

      const shaped = publicPurchase(purchase);
      res.json({ ok: true, purchase: shaped, payment: shaped.payment });
    } catch (err: any) {
      res.status(err.status || 500).json({ error: err.message || 'Failed to start Market Plus purchase' });
    }
  }

  /** GET /api/storefront/membership/plus/purchases — buyer's purchase history */
  static async listPlusPurchases(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const rows = await (prisma as any).membershipPurchase.findMany({
        where: { buyerId },
        orderBy: { createdAt: 'desc' },
        take: 50
      });
      res.json({ items: rows.map(publicPurchase) });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load purchase history' });
    }
  }

  /** GET /api/storefront/membership/plus/purchases/:id — status; refreshes provider status if still PENDING */
  static async getPlusPurchase(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const id = String(req.params.id || '').trim();
      let purchase = await (prisma as any).membershipPurchase.findFirst({ where: { id, buyerId } });
      if (!purchase) {
        return res.status(404).json({ error: 'Purchase not found.', errorKey: 'err_purchase_not_found' });
      }
      const payStatus = String(purchase.paymentStatus || '').toUpperCase();
      if (isOnlineMethod(purchase.paymentMethod)) {
        if (payStatus === 'PENDING') {
          await PaymentWebhookController.confirmMembershipPayment(purchase);
          purchase = await (prisma as any).membershipPurchase.findUnique({ where: { id } });
        } else if (payStatus === 'CANCELLED' || payStatus === 'FAILED' || payStatus === 'EXPIRED') {
          await PaymentWebhookController.confirmMembershipCapture(purchase);
          purchase = await (prisma as any).membershipPurchase.findUnique({ where: { id } });
        }
      }
      res.json(publicPurchase(purchase));
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to check purchase status.' });
    }
  }

  /** POST /api/storefront/membership/plus/purchases/:id/restore — resume a pending online payment */
  static async restorePlusPurchase(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required' });
      const id = String(req.params.id || '').trim();
      const purchase = await (prisma as any).membershipPurchase.findFirst({ where: { id, buyerId } });
      if (!purchase) {
        return res.status(404).json({ error: 'Purchase not found.', errorKey: 'err_purchase_not_found' });
      }
      if (purchase.paymentStatus !== 'PENDING') {
        return res.status(400).json({
          error: 'This purchase is no longer pending.',
          errorKey: 'err_purchase_not_pending'
        });
      }
      if (!isOnlineMethod(purchase.paymentMethod)) {
        return res.status(400).json({
          error: 'This purchase does not require online payment.',
          errorKey: 'err_purchase_not_online'
        });
      }
      if (purchase.reservedUntil && new Date(purchase.reservedUntil).getTime() < Date.now()) {
        await markMembershipFailedOrExpired(purchase.id, 'EXPIRED');
        return res.status(410).json({
          error: 'This payment session expired. Start a new purchase.',
          errorKey: 'err_purchase_expired'
        });
      }
      res.json(publicPurchase(purchase));
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to restore purchase' });
    }
  }

  /** GET /api/seller/promotions/catalog */
  static async sellerCatalog(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const catalog = await getMonetizationCatalog();
      const balanceIqd = await sellerWalletBalanceIqd(sid);
      const paidStatus = await getSellerPaidStatus(sid);
      const storefrontOrgId = await resolveStorefrontOrgId();
      const onlineMethods = storefrontOrgId
        ? (await listPublicPaymentMethods(storefrontOrgId, 'en')).filter((m) => m.id !== 'COD')
        : [];
      const paymentMethods = [
        {
          id: 'WALLET',
          label: 'Lani Bank (wallet credits)',
          type: 'wallet',
          balanceIqd
        },
        ...onlineMethods
      ];
      res.json({
        ...catalog,
        walletBalanceIqd: balanceIqd,
        kinds: PROMO_KINDS,
        paidStatus,
        paymentMethods
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load catalog' });
    }
  }

  /** GET /api/seller/promotions/status — active entitlements remaining time */
  static async sellerPaidStatus(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      res.json(await getSellerPaidStatus(sid));
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load status' });
    }
  }

  /** GET /api/storefront/auth/otp-limits — remaining OTP daily attempts (optional UI) */
  static async otpLimits(req: any, res: Response) {
    try {
      const phone = String(req.query.phone || req.body?.phone || '').trim();
      const deviceId = String(req.headers['x-device-id'] || req.query.deviceId || '').trim();
      const peek = await peekDailyAbuseRemaining({
        action: 'otp_start',
        ip: clientIp(req),
        phone: phone || null,
        deviceId: deviceId || null
      });
      res.json({ status: 'ok', ...peek });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed' });
    }
  }

  /** POST /api/seller/promotions/quote { kind } */
  static async quote(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const quote = await quotePromotion(String(req.body?.kind || ''));
      res.json(quote);
    } catch (err: any) {
      res.status(err.status || 500).json({ error: err.message || 'Quote failed' });
    }
  }

  /** POST /api/seller/promotions/purchase */
  static async purchase(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const kind = String(req.body?.kind || '').toUpperCase();
      let productId = req.body?.productId ? String(req.body.productId).trim() : null;
      const categoryId = req.body?.categoryId ? String(req.body.categoryId) : null;
      const paymentMethod = normalizeSellerMonetizationMethod(req.body?.paymentMethod);
      const qiInAppCard =
        paymentMethod === 'QI' &&
        (req.body?.qiInAppCard === true ||
          req.body?.qiInAppCard === 'true' ||
          req.body?.qiInAppCard == null);
      if (['FEED_SPONSORED', 'SEARCH_SPONSORED', 'BUMP', 'VIDEO_FEED', 'DEALS_SLOT'].includes(kind) && !productId) {
        return res.status(400).json({ error: 'productId required for this promotion kind' });
      }
      if (productId) {
        // Clients send public LC SKU (or UUID). Resolve to internal Product.id.
        const resolved = await resolveProductId(productId);
        const p = resolved
          ? await prisma.product.findFirst({ where: { id: resolved, sellerId: sid } })
          : null;
        if (!p) {
          return res.status(404).json({
            error: 'Product not found for this seller',
            errorKey: 'err_product_not_found_org'
          });
        }
        productId = p.id;
      }
      const result = await startSellerMonetizationPurchase({
        sellerId: sid,
        skuType: 'PROMO',
        skuId: kind,
        productId,
        categoryId,
        payload: req.body?.payload && typeof req.body.payload === 'object' ? req.body.payload : null,
        paymentMethod,
        qiInAppCard
      });
      if (!result.ok) {
        return res.status(result.status || 500).json({
          error: result.error,
          errorKey: result.errorKey,
          purchase: result.purchase ? publicSellerMonetizationPurchase(result.purchase) : undefined
        });
      }
      const shaped = publicSellerMonetizationPurchase(result.purchase);
      res.json({
        ok: true,
        purchase: shaped,
        promotion: result.promotion || null,
        payment: result.payment || shaped.payment
      });
    } catch (err: any) {
      res.status(err.status || 500).json({ error: err.message || 'Purchase failed' });
    }
  }

  /** GET /api/seller/promotions */
  static async listMine(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const rows = await (prisma as any).listingPromotion.findMany({
        where: { sellerId: sid },
        orderBy: { createdAt: 'desc' },
        take: 100
      });
      res.json({ items: rows });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to list promotions' });
    }
  }

  /** GET /api/seller/promotions/purchases/:id — status; confirms via provider if still PENDING */
  static async getSellerPurchase(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const id = String(req.params.id || '').trim();
      let purchase = await (prisma as any).sellerMonetizationPurchase.findFirst({
        where: { id, sellerId: sid }
      });
      if (!purchase) {
        return res.status(404).json({ error: 'Purchase not found.', errorKey: 'err_purchase_not_found' });
      }
      const meta = (purchase.paymentMeta as any) || {};
      const inApp = String(meta.mode || '').toUpperCase() === 'IN_APP_CARD';
      if (
        purchase.paymentStatus === 'PENDING' &&
        isOnlineMethod(purchase.paymentMethod) &&
        !inApp
      ) {
        await PaymentWebhookController.confirmSellerMonetizationPayment(purchase);
        purchase = await (prisma as any).sellerMonetizationPurchase.findUnique({ where: { id } });
      }
      res.json(publicSellerMonetizationPurchase(purchase));
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to check purchase status.' });
    }
  }

  /** POST /api/seller/promotions/purchases/:id/qi/charge — SuperQi in-app card */
  static async qiCharge(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const id = String(req.params.id || '').trim();
      let purchase = await (prisma as any).sellerMonetizationPurchase.findFirst({
        where: { id, sellerId: sid }
      });
      if (!purchase) {
        return res.status(404).json({ error: 'Purchase not found.', errorKey: 'err_purchase_not_found' });
      }
      if (String(purchase.paymentMethod || '').toUpperCase() !== 'QI') {
        return res.status(400).json({
          error: 'Purchase is not a SuperQi payment.',
          errorKey: 'err_payment_method'
        });
      }
      if (String(purchase.paymentStatus || '').toUpperCase() === 'PAID') {
        return res.json({
          purchaseId: id,
          paymentStatus: 'PAID',
          already: true,
          purchase: publicSellerMonetizationPurchase(purchase)
        });
      }
      if (String(purchase.paymentStatus || '').toUpperCase() !== 'PENDING') {
        return res.status(409).json({
          error: 'Purchase is not awaiting payment.',
          errorKey: 'err_payment_not_pending'
        });
      }

      const card = parseSellerQiCardBody(req.body);
      if (!card.ok) {
        return res.status(400).json({ error: card.error, errorKey: card.errorKey });
      }

      const amountIqd = toIntegerIqd(purchase.amountIqd);
      const storefrontOrgId = await resolveStorefrontOrgId();
      if (!storefrontOrgId) {
        return res.status(503).json({
          error: 'Storefront organization is not configured.',
          errorKey: 'err_storefront_org'
        });
      }
      const settings = await loadOrgSettingsMap(storefrontOrgId);
      const creds = credentialsFor('QI', settings);
      if (!creds) {
        return res.status(400).json({
          error: 'SuperQi is not available.',
          errorKey: 'err_payment_unavailable'
        });
      }

      if (providerDemoEnabled('QI')) {
        const paid = await markSellerMonetizationPaid(purchase.id, amountIqd);
        if (!paid.ok && !(paid as any).already) {
          return res.status(502).json({
            error: 'Could not mark demo payment paid.',
            errorKey: 'err_qi_charge_failed'
          });
        }
        purchase = await (prisma as any).sellerMonetizationPurchase.findUnique({ where: { id } });
        return res.json({
          purchaseId: id,
          paymentStatus: purchase?.paymentStatus || 'PAID',
          demo: true,
          purchase: publicSellerMonetizationPurchase(purchase)
        });
      }

      const provider = getProvider('QI');
      const created = await provider.createPayment({
        orderId: purchase.id,
        amountIqd,
        description: `Lani Promote #${purchase.id.slice(0, 8)}`,
        callbackUrl: paymentCallbackUrl('QI'),
        credentials: creds,
        appChannel: false,
        paymentData: card.data,
        browserInfo: undefined
      });

      const qiStatus = String((created.raw as any)?.status || '').toUpperCase();
      const metaPrev = (purchase.paymentMeta as any) || {};
      purchase = await (prisma as any).sellerMonetizationPurchase.update({
        where: { id: purchase.id },
        data: {
          externalPaymentId: created.externalPaymentId,
          reservedUntil: created.validUntil
            ? new Date(created.validUntil)
            : purchase.reservedUntil,
          paymentMeta: {
            ...metaPrev,
            mode: 'IN_APP_CARD',
            provider: 'QI',
            providerPaymentId: created.externalPaymentId,
            requestId: created.requestId || null,
            validUntil: created.validUntil || null,
            payUrl: null,
            personalAppLink: null,
            qiStatus,
            maskedPan: (created.raw as any)?.maskedPan || null
          }
        }
      });

      if (qiStatus === 'SUCCESS' || qiStatus === 'PAID' || qiStatus === 'COMPLETED') {
        const paid = await markSellerMonetizationPaid(purchase.id, amountIqd);
        if (!paid.ok && !(paid as any).already) {
          return res.status(502).json({
            error: 'Payment succeeded at SuperQi but fulfillment failed. Contact support.',
            errorKey: 'err_qi_mark_paid'
          });
        }
        purchase = await (prisma as any).sellerMonetizationPurchase.findUnique({ where: { id } });
        return res.json({
          purchaseId: id,
          paymentStatus: purchase?.paymentStatus || 'PAID',
          paymentId: created.externalPaymentId,
          maskedPan: (created.raw as any)?.maskedPan || null,
          purchase: publicSellerMonetizationPurchase(purchase)
        });
      }

      if (
        qiStatus === 'FAILED' ||
        qiStatus === 'DECLINED' ||
        qiStatus === 'CANCELLED' ||
        qiStatus === 'AUTHENTICATION_FAILED'
      ) {
        return res.status(402).json({
          error: 'Card was declined. Check details or try another card.',
          errorKey: 'err_qi_card_declined',
          paymentStatus: 'PENDING',
          qiStatus
        });
      }

      return res.status(202).json({
        error: 'Additional authentication is required. Try again or pick another method.',
        errorKey: 'err_qi_auth_required',
        paymentStatus: 'PENDING',
        qiStatus,
        paymentId: created.externalPaymentId,
        purchase: publicSellerMonetizationPurchase(purchase)
      });
    } catch (err: any) {
      const key = String(err?.errorKey || 'err_qi_charge_failed').trim();
      const msg = String(err?.message || 'SuperQi charge failed.');
      const safe = msg.replace(/\d{12,19}/g, '[pan]').slice(0, 240);
      return res
        .status(
          key === 'err_qi_card_number' ||
            key === 'err_qi_card_cvc' ||
            key === 'err_qi_card_expiry' ||
            key === 'err_qi_card_holder' ||
            key === 'err_qi_card_declined'
            ? 400
            : 502
        )
        .json({
          error: safe,
          errorKey: key || 'err_qi_charge_failed'
        });
    }
  }

  /** POST /api/seller/promotions/badge { badge: verified|fast, paymentMethod? } */
  static async buyBadge(req: any, res: Response) {
    try {
      const sid = sellerIdFrom(req);
      if (!sid) return res.status(401).json({ error: 'Unauthorized' });
      const badge = String(req.body?.badge || '').toLowerCase() === 'fast' ? 'fast' : 'verified';
      const paymentMethod = normalizeSellerMonetizationMethod(req.body?.paymentMethod);
      const qiInAppCard =
        paymentMethod === 'QI' &&
        (req.body?.qiInAppCard === true ||
          req.body?.qiInAppCard === 'true' ||
          req.body?.qiInAppCard == null);
      const result = await startSellerMonetizationPurchase({
        sellerId: sid,
        skuType: 'BADGE',
        skuId: badge,
        paymentMethod,
        qiInAppCard
      });
      if (!result.ok) {
        return res.status(result.status || 500).json({
          error: result.error,
          errorKey: result.errorKey,
          purchase: result.purchase ? publicSellerMonetizationPurchase(result.purchase) : undefined
        });
      }
      const shaped = publicSellerMonetizationPurchase(result.purchase);
      if (result.badge) {
        return res.json({
          ...result.badge,
          purchase: shaped,
          payment: result.payment || shaped.payment
        });
      }
      res.json({
        ok: true,
        purchase: shaped,
        payment: result.payment || shaped.payment
      });
    } catch (err: any) {
      res.status(err.status || 500).json({ error: err.message || 'Badge purchase failed' });
    }
  }

  /** GET /api/platform/monetization/settings */
  static async adminGetSettings(_req: Request, res: Response) {
    try {
      res.json(await getMonetizationCatalog());
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed' });
    }
  }

  /** PUT /api/platform/monetization/settings */
  static async adminPutSettings(req: Request, res: Response) {
    try {
      const body = req.body || {};
      const map: Record<string, unknown> = {
        'platform:freeShippingThresholdIqd': body.freeShippingThresholdIqd,
        'platform:marketPlusPriceIqd': body.marketPlus?.priceIqd ?? body.marketPlusPriceIqd,
        'platform:marketPlusDays': body.marketPlus?.days ?? body.marketPlusDays,
        'platform:marketPlusPlans':
          Array.isArray(body.marketPlus?.plans) && body.marketPlus.plans.length
            ? JSON.stringify(body.marketPlus.plans)
            : undefined,
        'platform:verifiedBadgePriceIqd': body.prices?.verifiedBadgeIqd ?? body.verifiedBadgePriceIqd,
        'platform:fastBadgePriceIqd': body.prices?.fastBadgeIqd ?? body.fastBadgePriceIqd,
        'platform:bumpPriceIqd': body.prices?.bumpIqd ?? body.bumpPriceIqd,
        'platform:heroSlotPriceIqd': body.prices?.heroSlotIqd ?? body.heroSlotPriceIqd,
        'platform:dealsSlotPriceIqd': body.prices?.dealsSlotIqd ?? body.dealsSlotPriceIqd,
        'platform:sponsoredFeedPriceIqd': body.prices?.sponsoredFeedIqd ?? body.sponsoredFeedPriceIqd,
        'platform:sponsoredSearchPriceIqd': body.prices?.sponsoredSearchIqd ?? body.sponsoredSearchPriceIqd,
        'platform:categoryPinPriceIqd': body.prices?.categoryPinIqd ?? body.categoryPinPriceIqd,
        'platform:videoFeedPriceIqd': body.prices?.videoFeedIqd ?? body.videoFeedPriceIqd,
        'platform:cityBoostPriceIqd': body.prices?.cityBoostIqd ?? body.cityBoostPriceIqd,
        'platform:heroSlotMax': body.slots?.heroMax ?? body.heroSlotMax,
        'platform:otpDailyLimitIp': body.otpDailyLimits?.ip ?? body.otpDailyLimitIp,
        'platform:otpDailyLimitPhone': body.otpDailyLimits?.phone ?? body.otpDailyLimitPhone,
        'platform:otpDailyLimitDevice':
          body.otpDailyLimits?.device ?? body.otpDailyLimitDevice,
        'platform:bnplPartnerFeePercent': body.bnpl?.partnerFeePercent ?? body.bnplPartnerFeePercent,
        'platform:bnplDefaultMonths': body.bnpl?.defaultMonths ?? body.bnplDefaultMonths,
        'platform:bnplEnabled':
          body.bnpl?.enabled === false || body.bnplEnabled === false ? 'false' : body.bnpl?.enabled != null || body.bnplEnabled != null ? 'true' : undefined
      };
      for (const [key, val] of Object.entries(map)) {
        if (val === undefined || val === null || val === '') continue;
        await prisma.setting.upsert({
          where: { key },
          create: { key, value: String(val) },
          update: { value: String(val) }
        });
      }
      res.json(await getMonetizationCatalog());
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to save settings' });
    }
  }

  /** GET /api/platform/monetization/promotions */
  static async adminListPromotions(req: Request, res: Response) {
    try {
      const activeOnly = String(req.query.active || '') === '1';
      const now = new Date();
      const items = await (prisma as any).listingPromotion.findMany({
        where: activeOnly
          ? { isActive: true, startsAt: { lte: now }, endsAt: { gte: now } }
          : {},
        orderBy: { createdAt: 'desc' },
        take: 200
      });
      res.json({ items });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to list' });
    }
  }

  /**
   * GET /api/platform/monetization/memberships
   *
   * Recent Market Plus purchases with status + linked membership/buyer.
   * Minimal admin view — no pagination; capped to 200 rows.
   */
  static async adminListMemberships(req: Request, res: Response) {
    try {
      const status = String(req.query.status || '').trim().toUpperCase();
      const limit = Math.min(200, Math.max(1, Number(req.query.limit) || 100));
      // membershipId is a plain string on MembershipPurchase (no Prisma relation yet).
      const rows = await (prisma as any).membershipPurchase.findMany({
        where: status ? { paymentStatus: status } : {},
        orderBy: { createdAt: 'desc' },
        take: limit,
        include: {
          buyer: { select: { id: true, name: true, phone: true, email: true } },
        },
      });
      const membershipIds = [
        ...new Set(
          rows
            .map((p: any) => String(p.membershipId || '').trim())
            .filter((id: string) => id.length > 0),
        ),
      ];
      const memberships =
        membershipIds.length > 0
          ? await (prisma as any).buyerMembership.findMany({
              where: { id: { in: membershipIds } },
              select: { id: true, plan: true, startsAt: true, endsAt: true },
            })
          : [];
      const membershipById = new Map<string, any>(
        memberships.map((m: any) => [String(m.id), m]),
      );
      const items = rows.map((p: any) => {
        const membership = membershipById.get(String(p.membershipId || '')) as
          | { startsAt?: Date; endsAt?: Date }
          | undefined;
        return {
          id: p.id,
          buyerId: p.buyerId,
          buyerName: p.buyer?.name || null,
          buyerPhone: p.buyer?.phone || null,
          buyerEmail: p.buyer?.email || null,
          planId: p.planId,
          planDays: p.planDays,
          amountIqd: p.amountIqd,
          paymentMethod: p.paymentMethod,
          paymentStatus: p.paymentStatus,
          membershipId: p.membershipId || null,
          membershipStartsAt: membership?.startsAt || null,
          membershipEndsAt: membership?.endsAt || null,
          createdAt: p.createdAt,
        };
      });
      res.json({ items });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to list memberships' });
    }
  }

  /** POST /api/platform/coupons — platform-funded coupon */
  static async adminCreatePlatformCoupon(req: Request, res: Response) {
    try {
      const code = String(req.body?.code || '')
        .trim()
        .toUpperCase()
        .replace(/\s+/g, '');
      if (code.length < 2) return res.status(400).json({ error: 'code required' });
      const type = String(req.body?.type || 'PERCENT').toUpperCase() === 'FIXED_IQD' ? 'FIXED_IQD' : 'PERCENT';
      const value = Math.max(0, Number(req.body?.value) || 0);
      const coupon = await (prisma as any).coupon.create({
        data: {
          sellerId: null,
          code,
          type,
          value,
          minOrderIqd: Math.max(0, Number(req.body?.minOrderIqd) || 0),
          maxUses: req.body?.maxUses != null ? Number(req.body.maxUses) : null,
          startsAt: req.body?.startsAt ? new Date(req.body.startsAt) : null,
          endsAt: req.body?.endsAt ? new Date(req.body.endsAt) : null,
          isActive: true,
          fundedBy: 'PLATFORM'
        }
      });
      res.status(201).json(coupon);
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to create coupon' });
    }
  }

  /** GET active heroes for chrome */
  static async activeHeroes() {
    const rows = await activePromotions(['HERO_BANNER']);
    return (rows || [])
      .map((r: any) => ({
        id: r.id,
        sellerId: r.sellerId,
        productId: r.productId,
        priority: r.priority,
        endsAt: r.endsAt,
        ...(r.payload && typeof r.payload === 'object' ? r.payload : {})
      }))
      .filter((b: any) => {
        const image = String(b.imageUrl || b.image || b.mediaUrl || '').trim();
        const title = String(
          b.title || b.titleCkb || b.titleEn || b.titleAr || ''
        ).trim();
        // Skip empty platform slots that only paint a blank blue card.
        return Boolean(image || title || b.productId);
      });
  }
}

function luhnOkSeller(pan: string): boolean {
  let sum = 0;
  let alt = false;
  for (let i = pan.length - 1; i >= 0; i--) {
    let n = pan.charCodeAt(i) - 48;
    if (n < 0 || n > 9) return false;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 === 0;
}

function parseSellerQiCardBody(body: any):
  | { ok: true; data: { paymentType: 'CARD'; pan: string; expDate: string; cvv: string; cardHolder: string } }
  | { ok: false; error: string; errorKey: string } {
  const cardHolder = String(body?.cardHolder || body?.holderName || '')
    .trim()
    .replace(/\s+/g, ' ')
    .slice(0, 64);
  const pan = String(body?.pan || body?.cardNumber || '').replace(/\D/g, '');
  const cvv = String(body?.cvv || body?.cvc || '').replace(/\D/g, '');

  let mm = String(body?.expMonth || '').replace(/\D/g, '');
  let yy = String(body?.expYear || '').replace(/\D/g, '');
  const expRaw = String(body?.expDate || body?.expiry || '').trim();
  if ((!mm || !yy) && expRaw) {
    const digits = expRaw.replace(/\D/g, '');
    if (digits.length === 4) {
      mm = digits.slice(0, 2);
      yy = digits.slice(2, 4);
    } else if (digits.length === 6) {
      mm = digits.slice(0, 2);
      yy = digits.slice(4, 6);
    } else {
      const m = expRaw.match(/^(\d{1,2})\s*[\/\-]\s*(\d{2,4})$/);
      if (m) {
        mm = m[1].padStart(2, '0');
        yy = m[2].length === 4 ? m[2].slice(2) : m[2];
      }
    }
  }
  mm = mm.padStart(2, '0').slice(-2);
  if (yy.length === 4) yy = yy.slice(2);
  yy = yy.padStart(2, '0').slice(-2);

  if (cardHolder.length < 2) {
    return { ok: false, error: 'Enter the cardholder name.', errorKey: 'err_qi_card_holder' };
  }
  if (pan.length < 13 || pan.length > 19 || !luhnOkSeller(pan)) {
    return { ok: false, error: 'Enter a valid card number.', errorKey: 'err_qi_card_number' };
  }
  if (cvv.length < 3 || cvv.length > 4) {
    return { ok: false, error: 'Enter a valid CVC.', errorKey: 'err_qi_card_cvc' };
  }
  const monthNum = Number(mm);
  if (!/^\d{2}$/.test(mm) || monthNum < 1 || monthNum > 12 || !/^\d{2}$/.test(yy)) {
    return { ok: false, error: 'Enter a valid expiry (MM/YY).', errorKey: 'err_qi_card_expiry' };
  }
  const expDate = `${yy}${mm}`;
  return {
    ok: true,
    data: {
      paymentType: 'CARD',
      pan,
      expDate,
      cvv,
      cardHolder
    }
  };
}
