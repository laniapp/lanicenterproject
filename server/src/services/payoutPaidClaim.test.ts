import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { claimPayoutPaid } from './payoutPaidClaim.js';

describe('claimPayoutPaid', () => {
  it('lets only the first overlapping mark-paid claim debit the wallet', async () => {
    let status = 'PENDING';
    const tx = {
      payoutRequest: {
        updateMany: async (args: {
          where: { id: string; status: { not: 'PAID' } };
          data: Record<string, unknown>;
        }) => {
          if (args.where.status.not !== 'PAID') return { count: 0 };
          if (status === 'PAID') return { count: 0 };
          status = String(args.data.status || status);
          return { count: 1 };
        }
      }
    };

    const first = await claimPayoutPaid(tx, 'payout-1', { status: 'PAID' });
    const second = await claimPayoutPaid(tx, 'payout-1', { status: 'PAID' });
    assert.equal(first, true);
    assert.equal(second, false);
    assert.equal(status, 'PAID');
  });
});
