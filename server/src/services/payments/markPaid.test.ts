import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { holdAlreadyReleased, providerPaymentApplies } from './paymentApply.js';

describe('providerPaymentApplies', () => {
  it('keeps a pending or failed online payment payable', () => {
    assert.equal(providerPaymentApplies('FIB', 'PENDING'), true);
    assert.equal(providerPaymentApplies('QI', 'FAILED'), true);
  });

  it('applies a capture that lands after the buyer cancelled', () => {
    assert.equal(providerPaymentApplies('FIB', 'CANCELLED'), true);
    assert.equal(providerPaymentApplies('ZAIN', 'CANCELLED'), true);
    assert.equal(holdAlreadyReleased('CANCELLED'), true);
  });

  it('does not revive a cancelled wallet or cash order', () => {
    assert.equal(providerPaymentApplies('WALLET', 'CANCELLED'), false);
    assert.equal(providerPaymentApplies('COD', 'CANCELLED'), false);
    assert.equal(providerPaymentApplies('FIB', 'EXPIRED'), false);
    assert.equal(providerPaymentApplies('FIB', 'PAID'), false);
    assert.equal(holdAlreadyReleased('PENDING'), false);
    assert.equal(holdAlreadyReleased('FAILED'), false);
  });
});
