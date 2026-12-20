import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { requireTenantSellerId } from '../middleware/sellerTenant.js';
import {
  bankSnapshot,
  buyerBalanceIqd,
  createTopup,
  failTopup,
  findWalletTopup,
  isBankRail,
  listBuyerEntries,
  listPendingTopups,
  markTopupPaid,
  postLedger,
  publicTopup,
  saveTopupPayment,
  sellerBalanceIqd
} from '../services/laniBank.js';
import { getProvider, paymentCallbackUrl } from '../services/payments/index.js';
import {
  credentialsFor,
  isOnlineMethod,
  loadOrgSettingsMap,
  normalizePaymentMethod
} from '../services/payments/methods.js';
import { resolveStorefrontOrgId } from '../services/storefrontOrg.js';
import { requirePlatformPermission, writePlatformAudit } from './platformShared.js';

function amountOf(raw: unknown): number {
  const n = Math.round(Number(raw) || 0);
  if (!Number.isFinite(n)) return 0;
  return n;
}

async function startTopup(opts: {
  kind: 'BUYER' | 'SELLER';
  buyerId?: string | null;
  sellerId?: string | null;
  amountIqd: number;
  paymentMethod: string;
}) {
  const sellerOrg = await resolveStorefrontOrgId();
  if (!sellerOrg) {
    return { status: 503, body: { error: 'Storefront is not configured.', errorKey: 'err_storefront_org' } };
  }
  const settings = await loadOrgSettingsMap(sellerOrg);
  const creds = credentialsFor(opts.paymentMethod as any, settings);
  if (!creds) {
    return { status: 400, body: { error: 'That payment method is not available.', errorKey: 'err_payment_unavailable' } };
  }
  const topup = await createTopup(opts);
  try {
    const provider = getProvider(opts.paymentMethod as any);
    const created = await provider.createPayment({
      orderId: topup.id,
      amountIqd: opts.amountIqd,
      description: `Lani wallet ${topup.id.slice(0, 8)}`,
      callbackUrl: paymentCallbackUrl(opts.paymentMethod as any),
      credentials: creds
    });
    const externalId =
      opts.paymentMethod === 'FASTPAY' || opts.paymentMethod === 'ASIAPAY'
        ? topup.id
        : created.externalPaymentId;
    const saved = await saveTopupPayment(
      topup.id,
      String(externalId || topup.id),
      {
        provider: opts.paymentMethod,
        qrCode: created.qrCode || null,
        payUrl: created.payUrl || null,
        readableCode: created.readableCode || null,
        personalAppLink: created.personalAppLink || null,
        validUntil: created.validUntil || null,
        providerPaymentId: created.externalPaymentId
      },
      created.validUntil ? new Date(created.validUntil) : null
    );
    return { status: 200, body: { ok: true, topup: publicTopup(saved) } };
  } catch (err: any) {
    await failTopup(topup.id, 'FAILED', String(err?.message || 'Payment failed'));
    return { status: 502, body: { error: err?.message || 'Payment failed to start.', errorKey: 'err_payment_failed' } };
  }
}

export async function confirmWalletTopup(topup: any) {
  if (!topup || !isOnlineMethod(topup.paymentMethod) || !topup.externalPaymentId) {
    return { ok: false as const, reason: 'not_online' };
  }
  const sellerId = await resolveStorefrontOrgId();
  if (!sellerId) return { ok: false as const, reason: 'no_storefront_org' };
  const settings = await loadOrgSettingsMap(sellerId);
  const creds = credentialsFor(topup.paymentMethod, settings);
  if (!creds) return { ok: false as const, reason: 'no_credentials' };
  const provider = getProvider(topup.paymentMethod);
  const lookupId =
    topup.paymentMethod === 'FASTPAY' || topup.paymentMethod === 'ASIAPAY'
      ? topup.id
      : String(topup.externalPaymentId);
  const status = await provider.getStatus(lookupId, creds);
  if (status.status === 'PAID') return markTopupPaid(topup.id, status.amountIqd);
  if (status.status === 'FAILED' || status.status === 'EXPIRED') {
    await failTopup(topup.id, status.status);
    return { ok: false as const, reason: status.status.toLowerCase() };
  }
  return { ok: false as const, reason: 'still_pending' };
}

/** Credit any captured top-up the 24s client poll already stopped watching. */
export async function confirmPendingWalletTopups(opts: {
  buyerId?: string | null;
  sellerId?: string | null;
}) {
  const pending = await listPendingTopups({ ...opts, take: 5 });
  for (const topup of pending) {
    try {
      await confirmWalletTopup(topup);
    } catch (err: any) {
      console.warn('[wallet] pending top-up confirm skipped', err?.message || err);
    }
  }
}

export class WalletController {
  static async buyerWallet(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required', errorKey: 'err_login_required' });
      try {
        await confirmPendingWalletTopups({ buyerId });
      } catch (err: any) {
        console.warn('[wallet] pending top-up sweep skipped', err?.message || err);
      }
      const [balanceIqd, entries] = await Promise.all([
        buyerBalanceIqd(buyerId),
        listBuyerEntries(buyerId)
      ]);
      res.json({ balanceIqd, currency: 'IQD', entries });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load wallet', errorKey: 'err_wallet' });
    }
  }

  static async buyerTopup(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required', errorKey: 'err_login_required' });
      const amountIqd = amountOf(req.body?.amountIqd);
      const paymentMethod = normalizePaymentMethod(req.body?.paymentMethod);
      if (amountIqd < 1000 || amountIqd > 20_000_000) {
        return res.status(400).json({ error: 'Amount is out of range.', errorKey: 'err_amount' });
      }
      if (!isOnlineMethod(paymentMethod)) {
        return res.status(400).json({ error: 'Choose an online payment method.', errorKey: 'err_payment_unavailable' });
      }
      const result = await startTopup({ kind: 'BUYER', buyerId, amountIqd, paymentMethod });
      res.status(result.status).json(result.body);
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to start top-up', errorKey: 'err_wallet' });
    }
  }

  static async buyerTopupStatus(req: any, res: Response) {
    try {
      const buyerId = String(req.buyer?.id || '').trim();
      if (!buyerId) return res.status(401).json({ error: 'Login required', errorKey: 'err_login_required' });
      const id = String(req.params.id || '').trim();
      let topup = await findWalletTopup(id);
      if (!topup || topup.buyerId !== buyerId) {
        return res.status(404).json({ error: 'Top-up not found.', errorKey: 'err_not_found' });
      }
      if (topup.paymentStatus === 'PENDING') {
        await confirmWalletTopup(topup);
        topup = await findWalletTopup(id);
      }
      const balanceIqd = await buyerBalanceIqd(buyerId);
      res.json({ topup: publicTopup(topup), balanceIqd });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to check top-up', errorKey: 'err_wallet' });
    }
  }

  static async sellerTopup(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const amountIqd = amountOf(req.body?.amountIqd);
      const paymentMethod = normalizePaymentMethod(req.body?.paymentMethod);
      if (amountIqd < 1000 || amountIqd > 20_000_000) {
        return res.status(400).json({ error: 'Amount is out of range.', errorKey: 'err_amount' });
      }
      if (!isOnlineMethod(paymentMethod)) {
        return res.status(400).json({ error: 'Choose an online payment method.', errorKey: 'err_payment_unavailable' });
      }
      const result = await startTopup({ kind: 'SELLER', sellerId, amountIqd, paymentMethod });
      res.status(result.status).json(result.body);
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message || 'Failed to start top-up', errorKey: err?.errorKey || 'err_wallet' });
    }
  }

  static async sellerTopupStatus(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      let topup = await findWalletTopup(id);
      if (!topup || topup.sellerId !== sellerId) {
        return res.status(404).json({ error: 'Top-up not found.', errorKey: 'err_not_found' });
      }
      if (topup.paymentStatus === 'PENDING') {
        await confirmWalletTopup(topup);
        topup = await findWalletTopup(id);
      }
      const balanceIqd = await sellerBalanceIqd(sellerId);
      res.json({ topup: publicTopup(topup), balanceIqd });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message || 'Failed to check top-up', errorKey: 'err_wallet' });
    }
  }

  static async bank(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.read')) return;
      res.json(await bankSnapshot());
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load the bank', errorKey: 'err_wallet' });
    }
  }

  static async adjust(req: Request, res: Response) {
    try {
      if (!requirePlatformPermission(req, res, 'money.write')) return;
      const kind = String(req.body?.kind || '').toLowerCase() === 'seller' ? 'seller' : 'buyer';
      const accountId = String(req.body?.id || '').trim();
      const direction = String(req.body?.direction || '').toLowerCase() === 'debit' ? 'debit' : 'credit';
      const amountIqd = amountOf(req.body?.amountIqd);
      const provider = String(req.body?.provider || 'OPS').toUpperCase();
      const note = String(req.body?.note || '').trim();
      if (!accountId) return res.status(400).json({ error: 'Account id required', errorKey: 'err_people_id' });
      if (!note) return res.status(400).json({ error: 'A note is required', errorKey: 'err_note' });
      if (amountIqd <= 0 || amountIqd > 500_000_000) {
        return res.status(400).json({ error: 'Amount is out of range.', errorKey: 'err_amount' });
      }
      if (!isBankRail(provider)) {
        return res.status(400).json({ error: 'Unknown rail', errorKey: 'err_rail' });
      }
      if (kind === 'buyer') {
        const found = await prisma.$queryRawUnsafe<{ id: string }[]>(
          `SELECT id FROM buyers WHERE id = $1 OR "publicId" = $1 LIMIT 1`,
          accountId
        );
        const buyerId = found[0]?.id;
        if (!buyerId) return res.status(404).json({ error: 'No account for that id', errorKey: 'err_people_not_found' });
        const posted = await postLedger({
          kind: 'buyer',
          accountId: buyerId,
          direction,
          amountIqd,
          provider,
          note
        });
        if (!posted.ok) return res.status(400).json({ error: 'Not enough balance', errorKey: posted.errorKey });
        await writePlatformAudit(req, 'bank.adjust', 'Buyer', buyerId, { direction, amountIqd, provider, note });
        return res.json({ ok: true, balanceIqd: posted.balanceIqd });
      }
      const foundSeller = await prisma.$queryRawUnsafe<{ id: string }[]>(
        `SELECT id FROM sellers WHERE id = $1 OR "publicId" = $1 LIMIT 1`,
        accountId
      );
      const sellerId = foundSeller[0]?.id;
      if (!sellerId) return res.status(404).json({ error: 'No account for that id', errorKey: 'err_people_not_found' });
      const posted = await postLedger({
        kind: 'seller',
        accountId: sellerId,
        direction,
        amountIqd,
        provider,
        note
      });
      if (!posted.ok) return res.status(400).json({ error: 'Not enough balance', errorKey: posted.errorKey });
      await writePlatformAudit(req, 'bank.adjust', 'Seller', sellerId, { direction, amountIqd, provider, note });
      res.json({ ok: true, balanceIqd: posted.balanceIqd });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to post', errorKey: 'err_wallet' });
    }
  }
}
