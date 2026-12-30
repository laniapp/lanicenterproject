/**
 * Lani Bank.
 * Buyer money: buyer_wallet_ledger_entries.
 * Seller money: wallet_ledger_entries.
 * A top-up credits the ledger only after the payment provider reports PAID.
 */
import { randomUUID } from 'crypto';
import { prisma } from '../db.js';
import { toIntegerIqd } from './payments/iqd.js';
import { finalizeStock, releaseStock, type ReserveLine } from './payments/stock.js';
import {
  paidWalletRefundDue,
  type WalletRefundOrder
} from './walletRefund.js';

const RAILS = ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY', 'BANK', 'CASH', 'OPS', 'WALLET', 'lani_wallet'] as const;

export function isBankRail(raw: string): boolean {
  return (RAILS as readonly string[]).includes(raw);
}

function num(raw: unknown): number {
  return Math.round(Number(raw) || 0);
}

async function withLock<T>(key: string, run: (tx: any) => Promise<T>): Promise<T> {
  return prisma.$transaction(async (tx) => {
    await tx.$executeRawUnsafe(`SELECT pg_advisory_xact_lock(hashtext($1)::bigint)`, key);
    return run(tx);
  });
}

export async function buyerBalanceIqd(buyerId: string): Promise<number> {
  const rows = await prisma.$queryRawUnsafe<{ bal: string | number | null }[]>(
    `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
     FROM buyer_wallet_ledger_entries WHERE "buyerId" = $1`,
    buyerId
  );
  return Math.max(0, num(rows[0]?.bal));
}

export async function sellerBalanceIqd(sellerId: string): Promise<number> {
  const rows = await prisma.$queryRawUnsafe<{ bal: string | number | null }[]>(
    `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
     FROM wallet_ledger_entries WHERE "sellerId" = $1`,
    sellerId
  );
  return Math.max(0, num(rows[0]?.bal));
}

export async function listBuyerEntries(buyerId: string, limit = 40) {
  const rows = await prisma.$queryRawUnsafe<any[]>(
    `SELECT id, provider, direction, "amountIqd", "orderId", note, "createdAt"
     FROM buyer_wallet_ledger_entries
     WHERE "buyerId" = $1
     ORDER BY "createdAt" DESC
     LIMIT $2`,
    buyerId,
    Math.min(80, Math.max(1, limit))
  );
  return rows.map(shapeEntry);
}

export async function listSellerEntries(sellerId: string, limit = 40) {
  const rows = await prisma.$queryRawUnsafe<any[]>(
    `SELECT id, provider, direction, "amountIqd", "orderId", note, "createdAt"
     FROM wallet_ledger_entries
     WHERE "sellerId" = $1
     ORDER BY "createdAt" DESC
     LIMIT $2`,
    sellerId,
    Math.min(80, Math.max(1, limit))
  );
  return rows.map(shapeEntry);
}

function shapeEntry(row: any) {
  return {
    id: row.id,
    provider: row.provider,
    direction: row.direction,
    amountIqd: num(row.amountIqd),
    orderId: row.orderId || null,
    note: row.note || '',
    createdAt: row.createdAt
  };
}

async function insertBuyer(
  tx: any,
  opts: {
    buyerId: string;
    direction: 'credit' | 'debit';
    amountIqd: number;
    provider: string;
    orderId?: string | null;
    note?: string | null;
    idempotencyKey?: string | null;
  }
) {
  const id = randomUUID();
  const rows = await tx.$queryRawUnsafe(
    `INSERT INTO buyer_wallet_ledger_entries
       (id, "buyerId", provider, direction, "amountIqd", "orderId", note, "idempotencyKey")
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
     ON CONFLICT ("idempotencyKey") DO NOTHING
     RETURNING id`,
    id,
    opts.buyerId,
    opts.provider,
    opts.direction,
    opts.amountIqd,
    opts.orderId || null,
    opts.note || null,
    opts.idempotencyKey || null
  );
  return Array.isArray(rows) && rows.length > 0;
}

async function insertSeller(
  tx: any,
  opts: {
    sellerId: string;
    direction: 'credit' | 'debit';
    amountIqd: number;
    provider: string;
    orderId?: string | null;
    note?: string | null;
  }
) {
  await tx.$executeRawUnsafe(
    `INSERT INTO wallet_ledger_entries
       (id, "sellerId", provider, direction, "amountIqd", "orderId", note)
     VALUES ($1,$2,$3,$4,$5,$6,$7)`,
    randomUUID(),
    opts.sellerId,
    opts.provider,
    opts.direction,
    opts.amountIqd,
    opts.orderId || null,
    opts.note || null
  );
}

export async function postLedger(opts: {
  kind: 'buyer' | 'seller';
  accountId: string;
  direction: 'credit' | 'debit';
  amountIqd: number;
  provider: string;
  note: string;
  orderId?: string | null;
  idempotencyKey?: string | null;
}): Promise<{ ok: true; balanceIqd: number; inserted: boolean } | { ok: false; errorKey: string }> {
  const amount = toIntegerIqd(opts.amountIqd);
  if (amount <= 0) return { ok: false, errorKey: 'err_amount' };
  if (!isBankRail(opts.provider)) return { ok: false, errorKey: 'err_rail' };
  const note = opts.note.trim().slice(0, 200);
  const lock = `${opts.kind}:${opts.accountId}`;
  return withLock(lock, async (tx) => {
    if (opts.kind === 'buyer') {
      const rows = await tx.$queryRawUnsafe(
        `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
         FROM buyer_wallet_ledger_entries WHERE "buyerId" = $1`,
        opts.accountId
      );
      const bal = num(rows[0]?.bal);
      if (opts.direction === 'debit' && bal < amount) return { ok: false, errorKey: 'err_wallet_short' };
      const inserted = await insertBuyer(tx, {
        buyerId: opts.accountId,
        direction: opts.direction,
        amountIqd: amount,
        provider: opts.provider,
        orderId: opts.orderId,
        note,
        idempotencyKey: opts.idempotencyKey
      });
      if (!inserted) return { ok: true, balanceIqd: Math.max(0, bal), inserted: false };
      const next = opts.direction === 'credit' ? bal + amount : bal - amount;
      return { ok: true, balanceIqd: Math.max(0, next), inserted: true };
    }
    const rows = await tx.$queryRawUnsafe(
      `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
       FROM wallet_ledger_entries WHERE "sellerId" = $1`,
      opts.accountId
    );
    const bal = num(rows[0]?.bal);
    if (opts.direction === 'debit' && bal < amount) return { ok: false, errorKey: 'err_wallet_short' };
    await insertSeller(tx, {
      sellerId: opts.accountId,
      direction: opts.direction,
      amountIqd: amount,
      provider: opts.provider,
      orderId: opts.orderId,
      note
    });
    const next = opts.direction === 'credit' ? bal + amount : bal - amount;
    return { ok: true, balanceIqd: Math.max(0, next), inserted: true };
  });
}

/**
 * Reverse a paid wallet checkout once: debit the seller, credit the buyer.
 * Safe to call again — seller rows are claimed under the seller lock and the
 * buyer credit uses `wallet-refund:{orderId}`.
 */
export async function refundPaidWalletOrder(
  order: WalletRefundOrder
): Promise<{ ok: true; already?: boolean; skipped?: boolean } | { ok: false; reason: string }> {
  const amount = paidWalletRefundDue(order);
  if (amount <= 0) return { ok: true, skipped: true };

  const orderId = String(order.id);
  const buyerId = String(order.buyerId);
  const sellerId = String(order.sellerId);
  const shortId = orderId.slice(0, 8);

  const sellerPosted = await withLock(`seller:${sellerId}`, async (tx) => {
    const existing = await tx.$queryRawUnsafe(
      `SELECT id FROM wallet_ledger_entries
       WHERE "sellerId" = $1 AND "orderId" = $2 AND direction = 'debit'
         AND provider = 'lani_wallet' AND note = $3
       LIMIT 1`,
      sellerId,
      orderId,
      `wallet refund ${shortId}`
    );
    if (Array.isArray(existing) && existing.length > 0) return { already: true as const };
    await insertSeller(tx, {
      sellerId,
      direction: 'debit',
      amountIqd: amount,
      provider: 'lani_wallet',
      orderId,
      note: `wallet refund ${shortId}`
    });
    return { already: false as const };
  });

  const buyerPosted = await postLedger({
    kind: 'buyer',
    accountId: buyerId,
    direction: 'credit',
    amountIqd: amount,
    provider: 'WALLET',
    note: `wallet refund ${shortId}`,
    orderId,
    idempotencyKey: `wallet-refund:${orderId}`
  });
  if (!buyerPosted.ok) return { ok: false, reason: buyerPosted.errorKey };
  return { ok: true, already: sellerPosted.already && !buyerPosted.inserted };
}

/** Pay a checkout from the buyer wallet and credit the seller ledger. */
export async function settleWalletCheckout(opts: {
  buyerId: string;
  sellerId: string;
  orderId: string;
  amountIqd: number;
  lines: ReserveLine[];
}): Promise<{ ok: true } | { ok: false; errorKey: string }> {
  const amount = toIntegerIqd(opts.amountIqd);
  if (amount <= 0) return { ok: false, errorKey: 'err_amount' };
  const posted = await postLedger({
    kind: 'buyer',
    accountId: opts.buyerId,
    direction: 'debit',
    amountIqd: amount,
    provider: 'WALLET',
    note: `order ${opts.orderId.slice(0, 8)}`,
    orderId: opts.orderId,
    idempotencyKey: `order:${opts.orderId}`
  });
  if (!posted.ok) {
    // Caller releases the reservation once. Releasing here as well dropped
    // stockReserved for other pending orders of the same SKU.
    return posted;
  }
  if (!posted.inserted) return { ok: true };
  await postLedger({
    kind: 'seller',
    accountId: opts.sellerId,
    direction: 'credit',
    amountIqd: amount,
    provider: 'lani_wallet',
    note: `wallet order ${opts.orderId.slice(0, 8)}`,
    orderId: opts.orderId
  });
  await (prisma as any).order.update({
    where: { id: opts.orderId },
    data: { paymentStatus: 'PAID', status: 'PROCESSING' }
  });
  await finalizeStock(opts.lines);
  await (prisma as any).cartItem.deleteMany({ where: { buyerId: opts.buyerId } }).catch(() => null);
  return { ok: true };
}

export async function createTopup(opts: {
  kind: 'BUYER' | 'SELLER';
  buyerId?: string | null;
  sellerId?: string | null;
  amountIqd: number;
  paymentMethod: string;
}) {
  const id = randomUUID();
  await prisma.$executeRawUnsafe(
    `INSERT INTO wallet_topups
       (id, "accountKind", "buyerId", "sellerId", "amountIqd", "paymentMethod", "paymentStatus", "updatedAt")
     VALUES ($1,$2,$3,$4,$5,$6,'PENDING', NOW())`,
    id,
    opts.kind,
    opts.buyerId || null,
    opts.sellerId || null,
    toIntegerIqd(opts.amountIqd),
    opts.paymentMethod
  );
  return findWalletTopup(id);
}

export async function findWalletTopup(idOrExternal: string) {
  const rows = await prisma.$queryRawUnsafe<any[]>(
    `SELECT * FROM wallet_topups WHERE id = $1 OR "externalPaymentId" = $1 ORDER BY "createdAt" DESC LIMIT 1`,
    idOrExternal
  );
  return rows[0] || null;
}

export async function listPendingTopups(opts: {
  buyerId?: string | null;
  sellerId?: string | null;
  take?: number;
}) {
  const take = Math.min(8, Math.max(1, Number(opts.take) || 5));
  if (opts.buyerId) {
    return prisma.$queryRawUnsafe<any[]>(
      `SELECT * FROM wallet_topups
       WHERE "buyerId" = $1 AND "paymentStatus" = 'PENDING'
       ORDER BY "createdAt" DESC
       LIMIT $2`,
      opts.buyerId,
      take
    );
  }
  if (opts.sellerId) {
    return prisma.$queryRawUnsafe<any[]>(
      `SELECT * FROM wallet_topups
       WHERE "sellerId" = $1 AND "paymentStatus" = 'PENDING'
       ORDER BY "createdAt" DESC
       LIMIT $2`,
      opts.sellerId,
      take
    );
  }
  return [];
}

export async function saveTopupPayment(id: string, externalPaymentId: string, meta: unknown, reservedUntil: Date | null) {
  await prisma.$executeRawUnsafe(
    `UPDATE wallet_topups
     SET "externalPaymentId" = $2, "paymentMeta" = $3::jsonb, "reservedUntil" = $4, "updatedAt" = NOW()
     WHERE id = $1`,
    id,
    externalPaymentId,
    JSON.stringify(meta ?? {}),
    reservedUntil
  );
  return findWalletTopup(id);
}

export async function failTopup(id: string, status: 'FAILED' | 'EXPIRED' | 'CANCELLED', error?: string) {
  await prisma.$executeRawUnsafe(
    `UPDATE wallet_topups
     SET "paymentStatus" = $2,
         "paymentMeta" = COALESCE("paymentMeta", '{}'::jsonb) || $3::jsonb,
         "updatedAt" = NOW()
     WHERE id = $1 AND "paymentStatus" = 'PENDING'`,
    id,
    status,
    JSON.stringify(error ? { error } : {})
  );
}

export async function markTopupPaid(id: string, confirmedAmountIqd?: number) {
  const topup = await findWalletTopup(id);
  if (!topup) return { ok: false as const, reason: 'not_found' };
  if (topup.paymentStatus === 'PAID') return { ok: true as const, already: true };
  if (topup.paymentStatus !== 'PENDING') return { ok: false as const, reason: `status_${topup.paymentStatus}` };
  const expected = num(topup.amountIqd);
  if (confirmedAmountIqd != null && Math.abs(toIntegerIqd(confirmedAmountIqd) - expected) > 1) {
    return { ok: false as const, reason: 'amount_mismatch' };
  }
  const kind = String(topup.accountKind) === 'SELLER' ? 'seller' : 'buyer';
  const accountId = kind === 'seller' ? String(topup.sellerId || '') : String(topup.buyerId || '');
  if (!accountId) return { ok: false as const, reason: 'no_account' };
  const posted = await postLedger({
    kind,
    accountId,
    direction: 'credit',
    amountIqd: expected,
    provider: String(topup.paymentMethod || 'OPS'),
    note: `topup ${String(topup.paymentMethod || '')}`,
    idempotencyKey: `topup:${id}`
  });
  if (!posted.ok) return { ok: false as const, reason: posted.errorKey };
  await prisma.$executeRawUnsafe(
    `UPDATE wallet_topups SET "paymentStatus" = 'PAID', "updatedAt" = NOW() WHERE id = $1`,
    id
  );
  return { ok: true as const, already: false, balanceIqd: posted.balanceIqd };
}

export function publicTopup(row: any) {
  if (!row) return null;
  const meta = row.paymentMeta && typeof row.paymentMeta === 'object' ? row.paymentMeta : {};
  return {
    id: row.id,
    accountKind: row.accountKind,
    amountIqd: num(row.amountIqd),
    paymentMethod: row.paymentMethod,
    paymentStatus: row.paymentStatus,
    createdAt: row.createdAt,
    payment: {
      provider: row.paymentMethod,
      paymentId: row.externalPaymentId || null,
      payUrl: meta.payUrl || meta.personalAppLink || null,
      qrCode: meta.qrCode || null,
      readableCode: meta.readableCode || null,
      personalAppLink: meta.personalAppLink || null,
      validUntil: meta.validUntil || null
    }
  };
}

export async function bankSnapshot() {
  const buyers = await prisma.$queryRawUnsafe<any[]>(
    `SELECT b.id, b."publicId", b.name, b.phone,
            COALESCE(SUM(CASE WHEN e.direction = 'credit' THEN e."amountIqd" ELSE -e."amountIqd" END), 0) AS bal
     FROM buyers b
     LEFT JOIN buyer_wallet_ledger_entries e ON e."buyerId" = b.id
     GROUP BY b.id
     ORDER BY bal DESC
     LIMIT 80`
  );
  const sellers = await prisma.$queryRawUnsafe<any[]>(
    `SELECT s.id, s."publicId", s.name,
            COALESCE(SUM(CASE WHEN e.direction = 'credit' THEN e."amountIqd" ELSE -e."amountIqd" END), 0) AS bal
     FROM sellers s
     LEFT JOIN wallet_ledger_entries e ON e."sellerId" = s.id
     GROUP BY s.id
     ORDER BY bal DESC
     LIMIT 80`
  );
  const recent = await prisma.$queryRawUnsafe<any[]>(
    `SELECT * FROM (
       SELECT 'buyer' AS kind, "buyerId" AS "accountId", provider, direction, "amountIqd", note, "createdAt"
       FROM buyer_wallet_ledger_entries
       UNION ALL
       SELECT 'seller' AS kind, "sellerId" AS "accountId", provider, direction, "amountIqd", note, "createdAt"
       FROM wallet_ledger_entries
     ) m
     ORDER BY "createdAt" DESC
     LIMIT 40`
  );
  const buyerHeld = buyers.reduce((sum, row) => sum + Math.max(0, num(row.bal)), 0);
  const sellerHeld = sellers.reduce((sum, row) => sum + Math.max(0, num(row.bal)), 0);
  return {
    buyerHeldIqd: buyerHeld,
    sellerHeldIqd: sellerHeld,
    buyers: buyers.map((row) => ({
      id: row.id,
      publicId: row.publicId,
      name: row.name,
      phone: row.phone,
      balanceIqd: Math.max(0, num(row.bal))
    })),
    sellers: sellers.map((row) => ({
      id: row.id,
      publicId: row.publicId,
      name: row.name,
      balanceIqd: Math.max(0, num(row.bal))
    })),
    recent: recent.map((row) => ({
      kind: row.kind,
      accountId: row.accountId,
      provider: row.provider,
      direction: row.direction,
      amountIqd: num(row.amountIqd),
      note: row.note || '',
      createdAt: row.createdAt
    }))
  };
}
