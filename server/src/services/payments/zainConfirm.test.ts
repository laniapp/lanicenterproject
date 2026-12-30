import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { resolveZainCallback, storedZainPaymentId, zainInquiryId } from './zainConfirm.js';

describe('zain callback confirmation', () => {
  it('reads the payment id saved at checkout', () => {
    assert.equal(storedZainPaymentId({ externalPaymentId: ' tx-1 ' }), 'tx-1');
    assert.equal(
      storedZainPaymentId({
        externalPaymentId: '',
        paymentMeta: { providerPaymentId: 'tx-meta' }
      }),
      'tx-meta'
    );
  });

  it('does not inquire a transaction id taken from an unsigned token', () => {
    assert.equal(
      zainInquiryId({
        tokenVerified: false,
        storedPaymentId: 'order-payment',
        claimedPaymentId: 'other-paid-payment'
      }),
      'order-payment'
    );
    assert.equal(
      zainInquiryId({
        tokenVerified: false,
        storedPaymentId: '',
        claimedPaymentId: 'other-paid-payment'
      }),
      ''
    );
  });

  it('ignores an unsigned success token when this order payment is still pending', () => {
    const outcome = resolveZainCallback({
      tokenVerified: false,
      tokenStatus: 'PAID',
      storedPaymentId: 'order-payment',
      claimedPaymentId: 'order-payment',
      inquiredPaymentId: 'order-payment',
      inquired: 'PENDING'
    });
    assert.equal(outcome.status, 'PENDING');
  });

  it('does not apply a captured inquiry for a different payment', () => {
    const outcome = resolveZainCallback({
      tokenVerified: false,
      tokenStatus: 'PENDING',
      storedPaymentId: 'big-order-payment',
      claimedPaymentId: 'small-paid-payment',
      inquiredPaymentId: 'small-paid-payment',
      inquired: 'PAID',
      inquiredAmountIqd: 250
    });
    assert.equal(outcome.status, 'PENDING');
  });

  it('applies a captured inquiry for this order and keeps that amount', () => {
    const outcome = resolveZainCallback({
      tokenVerified: false,
      tokenStatus: 'PENDING',
      tokenAmountIqd: 1,
      storedPaymentId: 'order-payment',
      claimedPaymentId: 'order-payment',
      inquiredPaymentId: 'order-payment',
      inquired: 'PAID',
      inquiredAmountIqd: 15000
    });
    assert.deepEqual(outcome, { status: 'PAID', amountIqd: 15000 });
  });

  it('lets a signed legacy token finish when inquiry stays pending', () => {
    const outcome = resolveZainCallback({
      tokenVerified: true,
      tokenStatus: 'PAID',
      tokenAmountIqd: 15000,
      storedPaymentId: 'order-payment',
      claimedPaymentId: 'order-payment',
      inquiredPaymentId: 'order-payment',
      inquired: 'PENDING'
    });
    assert.deepEqual(outcome, { status: 'PAID', amountIqd: 15000 });
  });

  it('does not cancel an order from an unsigned failure token', () => {
    const outcome = resolveZainCallback({
      tokenVerified: false,
      tokenStatus: 'FAILED',
      storedPaymentId: 'order-payment',
      claimedPaymentId: '',
      inquiredPaymentId: 'order-payment',
      inquired: 'PENDING'
    });
    assert.equal(outcome.status, 'PENDING');
  });

  it('lets a failed inquiry for this order cancel a signed paid token', () => {
    const outcome = resolveZainCallback({
      tokenVerified: true,
      tokenStatus: 'PAID',
      tokenAmountIqd: 15000,
      storedPaymentId: 'order-payment',
      claimedPaymentId: 'order-payment',
      inquiredPaymentId: 'order-payment',
      inquired: 'FAILED'
    });
    assert.equal(outcome.status, 'FAILED');
  });
});
