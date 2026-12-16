import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { runWalletCharge } from './walletCouponCheckout.js';

describe('runWalletCharge', () => {
  it('does not debit the wallet when the coupon is already used up', async () => {
    const calls: string[] = [];
    const result = await runWalletCharge({
      couponId: 'coupon-1',
      claimCoupon: async () => {
        calls.push('claim');
        return { ok: false };
      },
      releaseCoupon: async () => {
        calls.push('release');
      },
      settle: async () => {
        calls.push('settle');
        return { ok: true };
      }
    });
    assert.deepEqual(result, { ok: false, errorKey: 'err_coupon_exhausted' });
    assert.deepEqual(calls, ['claim']);
  });

  it('returns the coupon when the wallet cannot cover the order', async () => {
    const calls: string[] = [];
    const result = await runWalletCharge({
      couponId: 'coupon-1',
      claimCoupon: async () => {
        calls.push('claim');
        return { ok: true };
      },
      releaseCoupon: async () => {
        calls.push('release');
      },
      settle: async () => {
        calls.push('settle');
        return { ok: false, errorKey: 'err_wallet_short' };
      }
    });
    assert.deepEqual(result, { ok: false, errorKey: 'err_wallet_short' });
    assert.deepEqual(calls, ['claim', 'settle', 'release']);
  });

  it('charges only after the coupon claim sticks', async () => {
    const calls: string[] = [];
    const result = await runWalletCharge({
      couponId: 'coupon-1',
      claimCoupon: async () => {
        calls.push('claim');
        return { ok: true };
      },
      releaseCoupon: async () => {
        calls.push('release');
      },
      settle: async () => {
        calls.push('settle');
        return { ok: true };
      }
    });
    assert.deepEqual(result, { ok: true });
    assert.deepEqual(calls, ['claim', 'settle']);
  });

  it('charges a wallet order that has no coupon', async () => {
    const calls: string[] = [];
    const result = await runWalletCharge({
      couponId: null,
      claimCoupon: async () => {
        calls.push('claim');
        return { ok: true };
      },
      releaseCoupon: async () => {
        calls.push('release');
      },
      settle: async () => {
        calls.push('settle');
        return { ok: true };
      }
    });
    assert.deepEqual(result, { ok: true });
    assert.deepEqual(calls, ['settle']);
  });
});
