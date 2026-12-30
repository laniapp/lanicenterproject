import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { membershipPaymentCanCapture } from './membershipCapture.js';

describe('membership payment capture gate', () => {
  it('applies a provider capture after checkout cancelled the pending row', () => {
    assert.equal(membershipPaymentCanCapture('PENDING'), true);
    assert.equal(membershipPaymentCanCapture('CANCELLED'), true);
    assert.equal(membershipPaymentCanCapture('FAILED'), true);
    assert.equal(membershipPaymentCanCapture('EXPIRED'), true);
  });

  it('does not reopen a purchase that is already paid', () => {
    assert.equal(membershipPaymentCanCapture('PAID'), false);
    assert.equal(membershipPaymentCanCapture(''), false);
  });
});
