import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { finishHeldPayment, holdWindowClosed } from './heldPayment.js';

describe('finishHeldPayment', () => {
  it('asks the provider before cancelling a closed hold', async () => {
    const calls: string[] = [];
    const result = await finishHeldPayment({
      windowClosed: true,
      persistFailure: false,
      inquire: async () => {
        calls.push('inquire');
        return { ok: true, already: false };
      },
      expire: async () => {
        calls.push('expire');
      }
    });
    assert.deepEqual(calls, ['inquire']);
    assert.equal(result.ok, true);
  });

  it('leaves an open hold pending when the provider has not captured', async () => {
    let expired = false;
    const result = await finishHeldPayment({
      windowClosed: false,
      persistFailure: false,
      inquire: async () => ({ ok: false, reason: 'still_pending' }),
      expire: async () => {
        expired = true;
      }
    });
    assert.equal(expired, false);
    assert.equal(result.reason, 'still_pending');
  });

  it('expires a closed hold only after the provider says it is still unpaid', async () => {
    const closed: string[] = [];
    const result = await finishHeldPayment({
      windowClosed: true,
      persistFailure: true,
      inquire: async () => ({ ok: false, reason: 'still_pending' }),
      expire: async (next) => {
        closed.push(next);
      }
    });
    assert.deepEqual(closed, ['EXPIRED']);
    assert.equal(result.reason, 'expired');
  });

  it('saves a provider failure that the inquiry left pending after the hold', async () => {
    const closed: string[] = [];
    const result = await finishHeldPayment({
      windowClosed: true,
      persistFailure: false,
      inquire: async () => ({ ok: false, reason: 'failed' }),
      expire: async (next) => {
        closed.push(next);
      }
    });
    assert.deepEqual(closed, ['FAILED']);
    assert.equal(result.reason, 'failed');
  });

  it('does not cancel a closed hold when the provider captured a mismatched amount', async () => {
    let expired = false;
    const result = await finishHeldPayment({
      windowClosed: true,
      persistFailure: false,
      inquire: async () => ({ ok: false, reason: 'amount_mismatch' }),
      expire: async () => {
        expired = true;
      }
    });
    assert.equal(expired, false);
    assert.equal(result.reason, 'amount_mismatch');
  });

  it('does not cancel when the provider cannot be asked', async () => {
    let expired = false;
    await assert.rejects(
      finishHeldPayment({
        windowClosed: true,
        persistFailure: false,
        inquire: async () => {
          throw new Error('provider down');
        },
        expire: async () => {
          expired = true;
        }
      })
    );
    assert.equal(expired, false);
  });
});

describe('holdWindowClosed', () => {
  it('is closed only for a past timestamp', () => {
    assert.equal(holdWindowClosed(null), false);
    assert.equal(holdWindowClosed(undefined), false);
    assert.equal(holdWindowClosed(new Date(Date.now() + 60_000)), false);
    assert.equal(holdWindowClosed(new Date(Date.now() - 1000)), true);
  });
});
