import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { creditPendingTopup } from './topupCredit.js';

/**
 * In-memory wallet_topups row. Updates apply only while the row is still PENDING,
 * so two overlapping confirms share one credit.
 */
function pendingSellerTopup() {
  const row = {
    id: 'topup-1',
    accountKind: 'SELLER',
    sellerId: 'seller-1',
    buyerId: null as string | null,
    amountIqd: 100000,
    paymentMethod: 'FIB',
    paymentStatus: 'PENDING'
  };
  const credits: unknown[][] = [];
  const tx = {
    async $queryRawUnsafe(sql: string, id: unknown) {
      if (!sql.includes('wallet_topups') || id !== row.id) return [];
      return [{ ...row }];
    },
    async $executeRawUnsafe(sql: string, ...args: unknown[]) {
      if (sql.includes('UPDATE wallet_topups')) {
        if (args[0] !== row.id || row.paymentStatus !== 'PENDING') return 0;
        row.paymentStatus = 'PAID';
        return 1;
      }
      if (sql.includes('wallet_ledger_entries')) {
        credits.push(args);
        return 1;
      }
      return 0;
    }
  };
  return { row, credits, tx };
}

describe('creditPendingTopup', () => {
  it('credits a seller top-up once when the poll and the webhook overlap', async () => {
    const { row, credits, tx } = pendingSellerTopup();
    const [first, second] = await Promise.all([
      creditPendingTopup(tx, row.id, 100000),
      creditPendingTopup(tx, row.id, 100000)
    ]);
    const paid = [first, second].filter((result) => result.ok && result.already === false);
    const repeats = [first, second].filter((result) => result.ok && result.already === true);
    assert.equal(paid.length, 1);
    assert.equal(repeats.length, 1);
    assert.equal(credits.length, 1);
    assert.equal(row.paymentStatus, 'PAID');
  });

  it('does not credit when the provider amount does not match the top-up', async () => {
    const { row, credits, tx } = pendingSellerTopup();
    const result = await creditPendingTopup(tx, row.id, 50000);
    assert.deepEqual(result, { ok: false, reason: 'amount_mismatch' });
    assert.equal(credits.length, 0);
    assert.equal(row.paymentStatus, 'PENDING');
  });
});
