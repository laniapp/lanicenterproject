// File: server/src/modules/paymentWebhookController.ts
import type { Request, Response } from 'express';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import {
  credentialsFor,
  getProvider,
  isOnlineMethod,
  loadOrgSettingsMap,
  markOrderFailedOrExpired,
  markOrderPaid,
  toIntegerIqd,
  type ProviderCredentials,
  type ProviderStatus
} from '../services/payments/index.js';
import { verifyZainRedirectToken } from '../services/payments/providers/zain.js';
import { resolveZainCallback, storedZainPaymentId, zainInquiryId } from '../services/payments/zainConfirm.js';
import { markMembershipFailedOrExpired, markMembershipPaid, markSellerMonetizationFailedOrExpired, markSellerMonetizationPaid } from '../services/promotions.js';
import { resolveStorefrontOrgId } from '../services/storefrontOrg.js';
import { recordPaymentWebhookFail } from '../services/opsEventService.js';
import { walletTopupLookupRefs } from './paymentWebhookTopup.js';
import { finishHeldPayment, holdWindowClosed } from '../services/payments/heldPayment.js';

export { walletTopupLookupRefs };

function assertOptionalWebhookSecret(req: Request, res: Response): boolean {
  const expected = String(process.env.PAYMENT_WEBHOOK_SECRET || '').trim();
  if (!expected) return true;
  const got = String(
    req.get('x-webhook-secret') ||
      req.get('x-payment-secret') ||
      req.query?.whsec ||
      ''
  ).trim();
  if (got && got === expected) return true;
  res.status(401).json({ error: 'Unauthorized webhook' });
  return false;
}

async function findOrderByExternalId(externalPaymentId: string) {
  return (prisma as any).order.findFirst({
    where: { externalPaymentId: String(externalPaymentId) }
  });
}

async function findMembershipPurchaseByExternalId(externalPaymentId: string) {
  return (prisma as any).membershipPurchase.findFirst({
    where: { externalPaymentId: String(externalPaymentId) }
  });
}

async function findSellerMonetizationByExternalId(externalPaymentId: string) {
  return (prisma as any).sellerMonetizationPurchase.findFirst({
    where: { externalPaymentId: String(externalPaymentId) }
  });
}

async function zainCallbackOutcome(
  row: { externalPaymentId?: string | null; paymentMeta?: unknown },
  verified: ReturnType<typeof verifyZainRedirectToken>,
  creds: ProviderCredentials | null
): Promise<{ status: ProviderStatus; amountIqd?: number }> {
  const storedPaymentId = storedZainPaymentId(row);
  const claimedPaymentId = String(verified.transactionId || '');
  const inquiryId = zainInquiryId({
    tokenVerified: verified.verified,
    storedPaymentId,
    claimedPaymentId
  });
  let inquired: ProviderStatus | null = null;
  let inquiredAmountIqd: number | undefined;
  if (creds && inquiryId) {
    try {
      const result = await getProvider('ZAIN').getStatus(inquiryId, creds);
      inquired = result.status;
      inquiredAmountIqd = result.amountIqd;
    } catch {
      /* provider unreachable — only a signed token may decide */
    }
  }
  return resolveZainCallback({
    tokenVerified: verified.verified,
    tokenStatus: verified.status,
    tokenAmountIqd: verified.amountIqd,
    storedPaymentId,
    claimedPaymentId,
    inquiredPaymentId: inquiryId,
    inquired,
    inquiredAmountIqd
  });
}

/** Confirm a wallet top-up by its id or provider payment id. Null when none matches. */
export async function confirmWalletTopupByRef(ref: string) {
  const id = String(ref || '').trim();
  if (!id) return null;
  const { confirmWalletTopup } = await import('./walletController.js');
  const { findWalletTopup } = await import('../services/laniBank.js');
  const topup = await findWalletTopup(id);
  if (!topup) return null;
  const result = await confirmWalletTopup(topup);
  return { topup, result };
}

async function confirmWalletTopupByRefs(refs: string[]) {
  for (const ref of refs) {
    const hit = await confirmWalletTopupByRef(ref);
    if (hit) return hit;
  }
  return null;
}

export async function confirmViaProvider(
  order: any,
  opts?: { persistFailure?: boolean }
) {
  if (!isOnlineMethod(order.paymentMethod)) {
    return { ok: false as const, reason: 'not_online' };
  }
  if (!order.sellerId || !order.externalPaymentId) {
    return { ok: false as const, reason: 'missing_refs' };
  }
  const settings = await loadOrgSettingsMap(order.sellerId);
  const creds = credentialsFor(order.paymentMethod, settings);
  if (!creds) return { ok: false as const, reason: 'no_credentials' };

  const provider = getProvider(order.paymentMethod);
  // Prefer orderId for FastPay validate (we set externalPaymentId to order id for FP)
  const lookupId =
    order.paymentMethod === 'FASTPAY' || order.paymentMethod === 'ASIAPAY'
      ? order.id
      : String(order.externalPaymentId);
  const status = await provider.getStatus(lookupId, creds);
  if (status.status === 'PAID') {
    return markOrderPaid(order.id, status.amountIqd);
  }
  if (status.status === 'FAILED' || status.status === 'EXPIRED') {
    if (opts?.persistFailure !== false) {
      await markOrderFailedOrExpired(order.id, status.status);
    }
    return { ok: false as const, reason: status.status.toLowerCase() };
  }
  return { ok: false as const, reason: 'still_pending' };
}

/** Market Plus purchases always use storefront-org credentials (single-tenant wallets). */
async function confirmMembershipViaProvider(purchase: any) {
  if (!isOnlineMethod(purchase.paymentMethod)) {
    return { ok: false as const, reason: 'not_online' };
  }
  if (!purchase.externalPaymentId) {
    return { ok: false as const, reason: 'missing_refs' };
  }
  const sellerId = await resolveStorefrontOrgId();
  if (!sellerId) return { ok: false as const, reason: 'no_storefront_org' };
  const settings = await loadOrgSettingsMap(sellerId);
  const creds = credentialsFor(purchase.paymentMethod, settings);
  if (!creds) return { ok: false as const, reason: 'no_credentials' };

  const provider = getProvider(purchase.paymentMethod);
  const lookupId =
    purchase.paymentMethod === 'FASTPAY' || purchase.paymentMethod === 'ASIAPAY'
      ? purchase.id
      : String(purchase.externalPaymentId);
  const status = await provider.getStatus(lookupId, creds);
  if (status.status === 'PAID') {
    return markMembershipPaid(purchase.id, status.amountIqd);
  }
  if (status.status === 'FAILED' || status.status === 'EXPIRED') {
    await markMembershipFailedOrExpired(purchase.id, status.status);
    return { ok: false as const, reason: status.status.toLowerCase() };
  }
  return { ok: false as const, reason: 'still_pending' };
}

/** Seller promo/badge purchases also use storefront-org credentials. */
async function confirmSellerMonetizationViaProvider(purchase: any) {
  if (!isOnlineMethod(purchase.paymentMethod)) {
    return { ok: false as const, reason: 'not_online' };
  }
  if (!purchase.externalPaymentId) {
    return { ok: false as const, reason: 'missing_refs' };
  }
  const sellerId = await resolveStorefrontOrgId();
  if (!sellerId) return { ok: false as const, reason: 'no_storefront_org' };
  const settings = await loadOrgSettingsMap(sellerId);
  const creds = credentialsFor(purchase.paymentMethod, settings);
  if (!creds) return { ok: false as const, reason: 'no_credentials' };

  const provider = getProvider(purchase.paymentMethod);
  const lookupId =
    purchase.paymentMethod === 'FASTPAY' || purchase.paymentMethod === 'ASIAPAY'
      ? purchase.id
      : String(purchase.externalPaymentId);
  const status = await provider.getStatus(lookupId, creds);
  if (status.status === 'PAID') {
    return markSellerMonetizationPaid(purchase.id, status.amountIqd);
  }
  if (status.status === 'FAILED' || status.status === 'EXPIRED') {
    await markSellerMonetizationFailedOrExpired(purchase.id, status.status);
    return { ok: false as const, reason: status.status.toLowerCase() };
  }
  return { ok: false as const, reason: 'still_pending' };
}

export class PaymentWebhookController {
  /** FIB callback — never trust body alone; re-fetch status from FIB. */
  static async fibWebhook(req: Request, res: Response) {
    try {
      if (!assertOptionalWebhookSecret(req, res)) return;
      const paymentId = String(req.body?.id || req.body?.paymentId || '').trim();
      if (!paymentId) return res.status(400).json({ error: 'payment id required' });
      const order = await findOrderByExternalId(paymentId);
      if (order) {
        const result = await confirmViaProvider(order);
        return res.json({ status: 'ok', result });
      }
      const purchase = await findMembershipPurchaseByExternalId(paymentId);
      if (purchase) {
        const result = await confirmMembershipViaProvider(purchase);
        return res.json({ status: 'ok', result });
      }
      const sellerPurchase = await findSellerMonetizationByExternalId(paymentId);
      if (sellerPurchase) {
        const result = await confirmSellerMonetizationViaProvider(sellerPurchase);
        return res.json({ status: 'ok', result });
      }
      const topupHit = await confirmWalletTopupByRef(paymentId);
      if (topupHit) {
        return res.json({ status: 'ok', result: topupHit.result });
      }
      res.status(404).json({ error: 'order not found' });
    } catch (err: any) {
      await recordPaymentWebhookFail('fib', err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'FIB webhook failed' });
    }
  }

  /** FastPay IPN — validate via FastPay API before PAID. */
  static async fastpayIpn(req: Request, res: Response) {
    try {
      if (!assertOptionalWebhookSecret(req, res)) return;
      const merchantOrderId = String(
        req.body?.merchant_order_id || req.body?.order_id || ''
      ).trim();
      if (!merchantOrderId) return res.status(400).json({ error: 'order id required' });
      const order =
        (await (prisma as any).order.findUnique({ where: { id: merchantOrderId } })) ||
        (await findOrderByExternalId(merchantOrderId));
      if (order) {
        const result = await confirmViaProvider(order);
        return res.json({ status: 'ok', result });
      }
      const purchase =
        (await (prisma as any).membershipPurchase.findUnique({ where: { id: merchantOrderId } })) ||
        (await findMembershipPurchaseByExternalId(merchantOrderId));
      if (purchase) {
        const result = await confirmMembershipViaProvider(purchase);
        return res.json({ status: 'ok', result });
      }
      const sellerPurchase =
        (await (prisma as any).sellerMonetizationPurchase.findUnique({
          where: { id: merchantOrderId }
        })) || (await findSellerMonetizationByExternalId(merchantOrderId));
      if (sellerPurchase) {
        const result = await confirmSellerMonetizationViaProvider(sellerPurchase);
        return res.json({ status: 'ok', result });
      }
      const topupHit = await confirmWalletTopupByRef(merchantOrderId);
      if (topupHit) {
        return res.json({ status: 'ok', result: topupHit.result });
      }
      res.status(404).json({ error: 'order not found' });
    } catch (err: any) {
      await recordPaymentWebhookFail('fastpay', err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'FastPay IPN failed' });
    }
  }

  /** ZainCash redirect/callback — verify JWT (v2 or legacy) with merchant secret. */
  static async zainCallback(req: Request, res: Response) {
    const wantsHtml =
      req.method === 'GET' &&
      (String(req.headers.accept || '').includes('text/html') ||
        String(req.headers.accept || '').includes('*/*') ||
        String(req.headers['sec-fetch-dest'] || '').toLowerCase() === 'document' ||
        !String(req.headers.accept || '').includes('application/json'));
    const finish = (ok: boolean, detail?: string) => {
      if (wantsHtml) {
        // Keep this page minimal — the app WebView closes itself on this URL.
        const title = ok ? 'Payment received' : 'Returning to app';
        const body = ok
          ? 'You can return to the Lani app.'
          : 'Return to the Lani app. We will update your order status.';
        return res
          .status(200)
          .type('html')
          .send(`<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title>
<style>html,body{margin:0;background:#f8fafc;font-family:system-ui,sans-serif;color:#0f172a}
main{max-width:28rem;margin:0 auto;padding:2.5rem 1.25rem;text-align:center}
h1{font-size:1.2rem;margin:0 0 .75rem}p{color:#475569;line-height:1.5;margin:0}</style></head>
<body><main><h1>${title}</h1><p>${body}</p></main>
<script>try{document.title=${JSON.stringify(ok ? 'lani-pay-ok' : 'lani-pay-return')}}catch(e){}</script>
</body></html>`);
      }
      if (ok) return res.json({ status: 'ok', ...(detail ? { detail } : {}) });
      return res.status(400).json({ error: detail || 'Unable to verify ZainCash token.', errorKey: 'err_zaincash_token' });
    };

    try {
      const token = String(
        req.query?.token ||
          req.query?.Token ||
          req.body?.token ||
          req.body?.Token ||
          ''
      ).trim();
      if (!token) return finish(false, 'token required');

      let verified: ReturnType<typeof verifyZainRedirectToken>;
      try {
        // Secret list is tried inside verifyZainRedirectToken.
        verified = verifyZainRedirectToken(token, String(ENV.ZAINCASH_CLIENT_SECRET || ENV.ZAINCASH_SECRET || ''));
      } catch {
        return finish(false, 'invalid token');
      }

      const matchOrder = async () => {
        if (verified.orderId) {
          const byId = await (prisma as any).order.findUnique({ where: { id: verified.orderId } });
          if (byId && byId.paymentMethod === 'ZAIN') return byId;
        }
        if (verified.transactionId) {
          const byTx = await (prisma as any).order.findFirst({
            where: {
              paymentMethod: 'ZAIN',
              OR: [
                { externalPaymentId: verified.transactionId },
                { paymentMeta: { path: ['providerPaymentId'], equals: verified.transactionId } }
              ]
            },
            orderBy: { createdAt: 'desc' }
          });
          if (byTx) return byTx;
        }
        return null;
      };

      const order = await matchOrder();
      if (order) {
        if (order.paymentStatus === 'PAID') return finish(true, 'already_paid');

        const settings = order.sellerId
          ? await loadOrgSettingsMap(order.sellerId)
          : new Map();
        const creds =
          credentialsFor('ZAIN', settings) ||
          credentialsFor('ZAIN', new Map());

        const outcome = await zainCallbackOutcome(order, verified, creds);

        if (outcome.status === 'PAID') {
          const paid = await markOrderPaid(order.id, outcome.amountIqd);
          return finish(paid.ok);
        }
        if (outcome.status === 'FAILED' || outcome.status === 'EXPIRED') {
          await markOrderFailedOrExpired(order.id, outcome.status === 'EXPIRED' ? 'EXPIRED' : 'FAILED');
          // Must not HTML-success — in-app WebView treats lani-pay-ok as paid.
          return finish(false, 'failed');
        }
        // Still pending — close WebView without a success chrome; app poll finalizes.
        return finish(false, 'pending');
      }

      // Membership purchases
      const sellerId = await resolveStorefrontOrgId();
      const creds = sellerId
        ? credentialsFor('ZAIN', await loadOrgSettingsMap(sellerId))
        : credentialsFor('ZAIN', new Map());
      if (creds) {
        let purchase: any = null;
        if (verified.orderId) {
          purchase = await (prisma as any).membershipPurchase.findUnique({
            where: { id: verified.orderId }
          });
        }
        if (!purchase && verified.transactionId) {
          purchase = await (prisma as any).membershipPurchase.findFirst({
            where: {
              paymentMethod: 'ZAIN',
              OR: [
                { externalPaymentId: verified.transactionId },
                { paymentMeta: { path: ['providerPaymentId'], equals: verified.transactionId } }
              ]
            },
            orderBy: { createdAt: 'desc' }
          });
        }
        if (purchase) {
          if (purchase.paymentStatus === 'PAID') return finish(true, 'already_paid');
          const outcome = await zainCallbackOutcome(purchase, verified, creds);
          if (outcome.status === 'PAID') {
            const paid = await markMembershipPaid(purchase.id, outcome.amountIqd);
            return finish(paid.ok);
          }
          if (outcome.status === 'FAILED' || outcome.status === 'EXPIRED') {
            await markMembershipFailedOrExpired(
              purchase.id,
              outcome.status === 'EXPIRED' ? 'EXPIRED' : 'FAILED'
            );
            return finish(false, 'failed');
          }
          return finish(false, 'pending');
        }

        // Seller promo/badge monetization purchases
        let sellerPurchase: any = null;
        if (verified.orderId) {
          sellerPurchase = await (prisma as any).sellerMonetizationPurchase.findUnique({
            where: { id: verified.orderId }
          });
        }
        if (!sellerPurchase && verified.transactionId) {
          sellerPurchase = await (prisma as any).sellerMonetizationPurchase.findFirst({
            where: {
              paymentMethod: 'ZAIN',
              OR: [
                { externalPaymentId: verified.transactionId },
                { paymentMeta: { path: ['providerPaymentId'], equals: verified.transactionId } }
              ]
            },
            orderBy: { createdAt: 'desc' }
          });
        }
        if (sellerPurchase) {
          if (sellerPurchase.paymentStatus === 'PAID') return finish(true, 'already_paid');
          const outcome = await zainCallbackOutcome(sellerPurchase, verified, creds);
          if (outcome.status === 'PAID') {
            const paid = await markSellerMonetizationPaid(sellerPurchase.id, outcome.amountIqd);
            return finish(paid.ok);
          }
          if (outcome.status === 'FAILED' || outcome.status === 'EXPIRED') {
            await markSellerMonetizationFailedOrExpired(
              sellerPurchase.id,
              outcome.status === 'EXPIRED' ? 'EXPIRED' : 'FAILED'
            );
            return finish(false, 'failed');
          }
          return finish(false, 'pending');
        }
      }

      const topupHit = await confirmWalletTopupByRefs(
        walletTopupLookupRefs(verified.orderId, verified.transactionId)
      );
      if (topupHit) {
        const { findWalletTopup } = await import('../services/laniBank.js');
        const refreshed = await findWalletTopup(String(topupHit.topup.id));
        if (String(refreshed?.paymentStatus || '') === 'PAID') return finish(true);
        if (
          String(refreshed?.paymentStatus || '') === 'FAILED' ||
          String(refreshed?.paymentStatus || '') === 'EXPIRED'
        ) {
          return finish(false, 'failed');
        }
        return finish(false, 'pending');
      }

      // Last resort: pending ZAIN orders + inquiry by external id from token
      if (verified.transactionId && creds) {
        const pending = await (prisma as any).order.findMany({
          where: { paymentMethod: 'ZAIN', paymentStatus: 'PENDING' },
          orderBy: { createdAt: 'desc' },
          take: 20
        });
        for (const o of pending) {
          const tx = o.externalPaymentId || (o.paymentMeta as any)?.providerPaymentId;
          if (tx && tx === verified.transactionId) {
            try {
              const inquired = await getProvider('ZAIN').getStatus(tx, creds);
              if (inquired.status === 'PAID') {
                const amount =
                  inquired.amountIqd ??
                  (verified.verified ? verified.amountIqd : undefined);
                const paid = await markOrderPaid(o.id, amount);
                if (paid.ok) return finish(true);
              }
            } catch {
              /* next */
            }
          }
        }
      }

      // Close WebView without success chrome; client poll will resolve status.
      return finish(false, 'unmatched');
    } catch (err: any) {
      await recordPaymentWebhookFail('zain', err);
      if (wantsHtml) {
        return res
          .status(200)
          .type('html')
          .send(`<!doctype html><html><body><h1>Returning to app</h1><p>Close this screen in Lani.</p>
<script>try{document.title='lani-pay-return'}catch(e){}</script></body></html>`);
      }
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'ZainCash callback failed' });
    }
  }

  /** Qi webhook — re-fetch status from Qi API. */
  static async qiWebhook(req: Request, res: Response) {
    try {
      if (!assertOptionalWebhookSecret(req, res)) return;
      const paymentId = String(req.body?.paymentId || req.body?.id || '').trim();
      if (!paymentId) return res.status(400).json({ error: 'payment id required' });
      const order = await findOrderByExternalId(paymentId);
      if (order) {
        const result = await confirmViaProvider(order);
        return res.json({ status: 'ok', result });
      }
      const purchase = await findMembershipPurchaseByExternalId(paymentId);
      if (purchase) {
        const result = await confirmMembershipViaProvider(purchase);
        return res.json({ status: 'ok', result });
      }
      const sellerPurchase = await findSellerMonetizationByExternalId(paymentId);
      if (sellerPurchase) {
        const result = await confirmSellerMonetizationViaProvider(sellerPurchase);
        return res.json({ status: 'ok', result });
      }
      const topupHit = await confirmWalletTopupByRef(paymentId);
      if (topupHit) {
        return res.json({ status: 'ok', result: topupHit.result });
      }
      res.status(404).json({ error: 'order not found' });
    } catch (err: any) {
      await recordPaymentWebhookFail('qi', err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'Qi webhook failed' });
    }
  }

  /** AsiaPay notify_url — confirm via queryOrder (never trust body alone). */
  static async asiapayWebhook(req: Request, res: Response) {
    try {
      if (!assertOptionalWebhookSecret(req, res)) return;
      const biz = req.body?.biz_content || {};
      const merchOrderId = String(
        biz.merch_order_id ||
          req.body?.merch_order_id ||
          req.body?.merchant_order_id ||
          ''
      ).trim();
      if (!merchOrderId) {
        return res.status(400).json({ error: 'merch_order_id required' });
      }
      const order =
        (await (prisma as any).order.findUnique({ where: { id: merchOrderId } })) ||
        (await findOrderByExternalId(merchOrderId));
      if (order) {
        const result = await confirmViaProvider(order);
        return res.json({ status: 'ok', result });
      }
      const purchase =
        (await (prisma as any).membershipPurchase.findUnique({
          where: { id: merchOrderId }
        })) || (await findMembershipPurchaseByExternalId(merchOrderId));
      if (purchase) {
        const result = await confirmMembershipViaProvider(purchase);
        return res.json({ status: 'ok', result });
      }
      const sellerPurchase =
        (await (prisma as any).sellerMonetizationPurchase.findUnique({
          where: { id: merchOrderId }
        })) || (await findSellerMonetizationByExternalId(merchOrderId));
      if (sellerPurchase) {
        const result = await confirmSellerMonetizationViaProvider(sellerPurchase);
        return res.json({ status: 'ok', result });
      }
      const topupHit = await confirmWalletTopupByRef(merchOrderId);
      if (topupHit) {
        return res.json({ status: 'ok', result: topupHit.result });
      }
      res.status(404).json({ error: 'order not found' });
    } catch (err: any) {
      await recordPaymentWebhookFail('asiapay', err);
      console.error(err);
      res.status(500).json({ errorKey: 'err_generic', error: 'AsiaPay webhook failed' });
    }
  }

  /** Qi browser return — confirm with provider before showing success copy. */
  static async qiReturnPage(req: Request, res: Response) {
    const finish = (ok: boolean) => {
      const title = ok ? 'Payment received' : 'Returning to app';
      const body = ok
        ? 'You can return to the Lani app.'
        : 'Return to the Lani app. We will update your order status.';
      return res
        .status(200)
        .type('html')
        .send(`<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title>
<style>html,body{margin:0;background:#f8fafc;font-family:system-ui,sans-serif;color:#0f172a}
main{max-width:28rem;margin:0 auto;padding:2.5rem 1.25rem;text-align:center}
h1{font-size:1.2rem;margin:0 0 .75rem}p{color:#475569;line-height:1.5;margin:0}</style></head>
<body><main><h1>${title}</h1><p>${body}</p></main>
<script>try{document.title=${JSON.stringify(ok ? 'lani-pay-ok' : 'lani-pay-return')}}catch(e){}</script>
</body></html>`);
    };

    try {
      const orderId = String(req.query.orderId || '').trim();
      const paymentId = String(
        req.query.paymentId || req.query.id || req.query.payment_id || ''
      ).trim();

      let order =
        orderId
          ? await (prisma as any).order.findUnique({ where: { id: orderId } })
          : null;
      if (!order && paymentId) {
        order = await findOrderByExternalId(paymentId);
      }
      if (!order) {
        const topupHit = await confirmWalletTopupByRefs(
          walletTopupLookupRefs(orderId, paymentId)
        );
        if (!topupHit) return finish(false);
        const { findWalletTopup } = await import('../services/laniBank.js');
        const refreshed = await findWalletTopup(String(topupHit.topup.id));
        return finish(String(refreshed?.paymentStatus || '') === 'PAID');
      }

      await confirmViaProvider(order, { persistFailure: true });
      const refreshed = await (prisma as any).order.findUnique({
        where: { id: order.id }
      });
      const paid = refreshed?.paymentStatus === 'PAID';
      const failed = refreshed?.paymentStatus === 'FAILED';
      if (failed) {
        return res.status(200).type('html').send(`<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Payment not completed</title>
<style>html,body{margin:0;background:#f8fafc;font-family:system-ui,sans-serif;color:#0f172a}
main{max-width:28rem;margin:0 auto;padding:2.5rem 1.25rem;text-align:center}
h1{font-size:1.2rem;margin:0 0 .75rem}p{color:#475569;line-height:1.5;margin:0;font-size:14px}</style></head>
<body><main><h1>Payment not completed</h1><p>Card payment was not confirmed. Return to Lani and try again with the sandbox test card (5213720304238582, CVV 642, exp 01/32).</p></main>
<script>try{document.title='lani-pay-return'}catch(e){}</script></body></html>`);
      }
      return finish(paid);
    } catch {
      return finish(false);
    }
  }

  /**
   * Ask the provider before a buyer cancel releases the hold.
   * When the capture already succeeded, mark the order paid and leave the
   * reservation for finalizeStock. Provider errors leave the cancel path free.
   */
  static async captureIfProviderPaid(order: any): Promise<boolean> {
    try {
      if (String(order?.paymentStatus || '').toUpperCase() === 'PAID') return true;
      if (!isOnlineMethod(String(order?.paymentMethod || ''))) return false;
      if (!order?.externalPaymentId || !order?.sellerId) return false;
      const result = await confirmViaProvider(order, { persistFailure: false });
      return Boolean(result && (result as { ok?: boolean }).ok);
    } catch {
      return false;
    }
  }

  /** Shared confirm helper used by storefront poll. */
  static async confirmOrderPayment(
    order: any,
    opts?: { persistFailure?: boolean }
  ) {
    if (order.paymentStatus === 'PAID') return { ok: true as const, already: true };
    return finishHeldPayment({
      windowClosed: holdWindowClosed(order.reservedUntil),
      persistFailure: opts?.persistFailure !== false,
      inquire: () => confirmViaProvider(order, opts),
      expire: (next) => markOrderFailedOrExpired(order.id, next)
    });
  }

  /** Shared confirm helper used by the Market Plus purchase-status poll. */
  static async confirmMembershipPayment(purchase: any) {
    if (purchase.paymentStatus === 'PAID') return { ok: true as const, already: true };
    return finishHeldPayment({
      windowClosed: holdWindowClosed(purchase.reservedUntil),
      persistFailure: true,
      inquire: () => confirmMembershipViaProvider(purchase),
      expire: (next) => markMembershipFailedOrExpired(purchase.id, next)
    });
  }

  /** Ask the provider about a membership purchase without closing the hold first. */
  static async confirmMembershipCapture(purchase: any) {
    if (purchase?.paymentStatus === 'PAID') return { ok: true as const, already: true };
    return confirmMembershipViaProvider(purchase);
  }

  /** Shared confirm helper used by the seller promo/badge purchase-status poll. */
  static async confirmSellerMonetizationPayment(purchase: any) {
    if (purchase.paymentStatus === 'PAID') return { ok: true as const, already: true };
    return finishHeldPayment({
      windowClosed: holdWindowClosed(purchase.reservedUntil),
      persistFailure: true,
      inquire: () => confirmSellerMonetizationViaProvider(purchase),
      expire: (next) => markSellerMonetizationFailedOrExpired(purchase.id, next)
    });
  }
}

// silence unused import warning in some builds
void toIntegerIqd;
