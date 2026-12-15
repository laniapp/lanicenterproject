import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { releaseExpiredPaymentHolds, unpaidHoldAction } from './holdRelease.js';

describe('unpaidHoldAction', () => {
  it('keeps a hold the provider already captured', () => {
    assert.equal(unpaidHoldAction({ ok: true }), 'keep');
  });

  it('releases an unpaid hold and a checkout that never started a charge', () => {
    assert.equal(unpaidHoldAction({ ok: false, reason: 'still_pending' }), 'release');
    assert.equal(unpaidHoldAction({ ok: false, reason: 'missing_refs' }), 'release');
  });

  it('does not release again when the inquiry already closed the order', () => {
    assert.equal(unpaidHoldAction({ ok: false, reason: 'failed' }), 'already_closed');
    assert.equal(unpaidHoldAction({ ok: false, reason: 'expired' }), 'already_closed');
  });

  it('keeps the hold when the captured amount does not match or the provider cannot be asked', () => {
    assert.equal(unpaidHoldAction({ ok: false, reason: 'amount_mismatch' }), 'keep');
    assert.equal(unpaidHoldAction({ ok: false, reason: 'no_credentials' }), 'keep');
  });
});

describe('releaseExpiredPaymentHolds', () => {
  it('asks the provider, then expires only the unpaid hold', async () => {
    const calls: string[] = [];
    const released = await releaseExpiredPaymentHolds({
      list: async () => [{ id: 'paid' }, { id: 'abandoned' }, { id: 'down' }],
      inquire: async (order) => {
        calls.push(`inquire:${order.id}`);
        if (order.id === 'paid') return { ok: true };
        if (order.id === 'down') throw new Error('provider down');
        return { ok: false, reason: 'still_pending' };
      },
      expire: async (orderId) => {
        calls.push(`expire:${orderId}`);
      }
    });
    assert.equal(released, 1);
    assert.deepEqual(calls, ['inquire:paid', 'inquire:abandoned', 'expire:abandoned', 'inquire:down']);
  });
});
