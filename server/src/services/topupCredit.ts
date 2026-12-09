import { randomUUID } from 'crypto';
import { toIntegerIqd } from './payments/iqd.js';

const RAILS = ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY', 'BANK', 'CASH', 'OPS', 'WALLET', 'lani_wallet'] as const;

export function isBankRail(raw: string): boolean {
  return (RAILS as readonly string[]).includes(raw);
}

function num(raw: unknown): number {
  return Math.round(Number(raw) || 0);
}

export type TopupTx = {
  $queryRawUnsafe: (query: string, ...values: unknown[]) => Promise<unknown>;
  $executeRawUnsafe: (query: string, ...values: unknown[]) => Promise<number>;
};

type TopupCreditResult =
  | { ok: false; reason: string }
  | { ok: true; already: true }
  | { ok: true; already: false; kind: 'buyer' | 'seller'; accountId: string };

export async function insertBuyer(
  tx: TopupTx,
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

export async function insertSeller(
  tx: TopupTx,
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

/**
 * Mark one pending top-up paid, then write its ledger credit, on the same transaction.
 * Seller ledger rows have no idempotency key. The status poll and the provider
 * webhook both confirm the same top-up, so the claim has to win before the credit.
 */
export async function creditPendingTopup(
  tx: TopupTx,
  id: string,
  confirmedAmountIqd?: number
): Promise<TopupCreditResult> {
  const rows = await tx.$queryRawUnsafe(`SELECT * FROM wallet_topups WHERE id = $1`, id);
  const topup = Array.isArray(rows) ? (rows[0] as Record<string, unknown> | undefined) : undefined;
  if (!topup) return { ok: false, reason: 'not_found' };
  const status = String(topup.paymentStatus || '');
  if (status === 'PAID') return { ok: true, already: true };
  if (status !== 'PENDING') return { ok: false, reason: `status_${status}` };

  const expected = num(topup.amountIqd);
  if (expected <= 0) return { ok: false, reason: 'err_amount' };
  if (confirmedAmountIqd != null && Math.abs(toIntegerIqd(confirmedAmountIqd) - expected) > 1) {
    return { ok: false, reason: 'amount_mismatch' };
  }
  const provider = String(topup.paymentMethod || 'OPS');
  if (!isBankRail(provider)) return { ok: false, reason: 'err_rail' };

  const kind = String(topup.accountKind) === 'SELLER' ? 'seller' : 'buyer';
  const accountId = kind === 'seller' ? String(topup.sellerId || '') : String(topup.buyerId || '');
  if (!accountId) return { ok: false, reason: 'no_account' };

  const claimed = await tx.$executeRawUnsafe(
    `UPDATE wallet_topups
     SET "paymentStatus" = 'PAID', "updatedAt" = NOW()
     WHERE id = $1 AND "paymentStatus" = 'PENDING'`,
    id
  );
  if (!Number(claimed)) {
    const again = await tx.$queryRawUnsafe(
      `SELECT "paymentStatus" FROM wallet_topups WHERE id = $1`,
      id
    );
    const next = Array.isArray(again)
      ? String((again[0] as { paymentStatus?: string } | undefined)?.paymentStatus || '')
      : '';
    if (next === 'PAID') return { ok: true, already: true };
    return { ok: false, reason: `status_${next || 'unknown'}` };
  }

  const note = `topup ${provider}`;
  if (kind === 'buyer') {
    await insertBuyer(tx, {
      buyerId: accountId,
      direction: 'credit',
      amountIqd: expected,
      provider,
      note,
      idempotencyKey: `topup:${id}`
    });
  } else {
    await insertSeller(tx, {
      sellerId: accountId,
      direction: 'credit',
      amountIqd: expected,
      provider,
      note
    });
  }
  return { ok: true, already: false, kind, accountId };
}
