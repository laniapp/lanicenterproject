import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { walletTopupLookupRefs } from './paymentWebhookTopup.js';

describe('wallet top-up webhook lookup', () => {
  it('keeps the top-up id and provider payment id, without blanks or duplicates', () => {
    assert.deepEqual(
      walletTopupLookupRefs(' topup-1 ', '', 'pay-9', 'topup-1', null, undefined),
      ['topup-1', 'pay-9']
    );
  });

  it('returns no refs when the callback has neither id', () => {
    assert.deepEqual(walletTopupLookupRefs('', '  ', undefined), []);
  });
});
