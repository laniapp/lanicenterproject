import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { holdAlreadyReleased, onlinePaymentPollConfirms, providerPaymentApplies } from './paymentApply.js';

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

  it('applies a capture that lands after the hold expired', () => {
    assert.equal(providerPaymentApplies('FIB', 'EXPIRED'), true);
    assert.equal(providerPaymentApplies('QI', 'EXPIRED'), true);
    assert.equal(holdAlreadyReleased('EXPIRED'), true);
    assert.equal(onlinePaymentPollConfirms('EXPIRED'), true);
  });

  it('deducts on-hand stock when a failed hold is paid later', () => {
    assert.equal(providerPaymentApplies('FIB', 'FAILED'), true);
    assert.equal(holdAlreadyReleased('FAILED'), true);
    assert.equal(onlinePaymentPollConfirms('FAILED'), true);
  });

  it('does not revive a cancelled wallet or cash order', () => {
    assert.equal(providerPaymentApplies('WALLET', 'CANCELLED'), false);
    assert.equal(providerPaymentApplies('COD', 'CANCELLED'), false);
    assert.equal(providerPaymentApplies('WALLET', 'EXPIRED'), false);
    assert.equal(providerPaymentApplies('COD', 'EXPIRED'), false);
    assert.equal(providerPaymentApplies('FIB', 'PAID'), false);
    assert.equal(holdAlreadyReleased('PENDING'), false);
    assert.equal(onlinePaymentPollConfirms('PENDING'), true);
    assert.equal(onlinePaymentPollConfirms('PAID'), false);
    assert.equal(onlinePaymentPollConfirms('CANCELLED'), false);
  });
});
