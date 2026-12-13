import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  grantSellerMonetizationOnce,
  resolveSellerMonetizationClaim,
} from './sellerMonetizationClaim.js';

describe('resolveSellerMonetizationClaim', () => {
  it('grants only the call that changed the purchase to paid', () => {
    assert.deepEqual(resolveSellerMonetizationClaim(1, 'PAID'), {
      ok: true,
      already: false,
    });
    assert.deepEqual(resolveSellerMonetizationClaim(0, 'PAID'), {
      ok: true,
      already: true,
    });
  });

  it('does not treat a lost race against a failure as a second promo', () => {
    assert.deepEqual(resolveSellerMonetizationClaim(0, 'EXPIRED'), {
      ok: false,
      reason: 'status_EXPIRED',
    });
  });
});

describe('grantSellerMonetizationOnce', () => {
  it('creates one promotion when the poll and the webhook both confirm', async () => {
    let status = 'PENDING';
    let grants = 0;

    async function confirm() {
      const count = status === 'PENDING' ? ((status = 'PAID'), 1) : 0;
      return grantSellerMonetizationOnce(count, status, async () => {
        grants += 1;
        return { promotionId: 'promo-1' };
      });
    }

    const first = await confirm();
    const second = await confirm();

    assert.equal(grants, 1);
    assert.deepEqual(first, {
      ok: true,
      already: false,
      granted: { promotionId: 'promo-1' },
    });
    assert.deepEqual(second, { ok: true, already: true });
  });
});
