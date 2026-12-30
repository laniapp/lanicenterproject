import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { paidWalletRefundDue } from './walletRefund.js';

describe('paidWalletRefundDue', () => {
  it('refunds a paid wallet checkout for the stored IQD total', () => {
    assert.equal(
      paidWalletRefundDue({
        id: 'ord-1',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
        paymentMethod: 'WALLET',
        paymentStatus: 'PAID',
        codAmountIqd: 25000
      }),
      25000
    );
  });

  it('does not refund cash, unpaid wallet, or a missing buyer', () => {
    assert.equal(
      paidWalletRefundDue({
        id: 'ord-2',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        codAmountIqd: 25000
      }),
      0
    );
    assert.equal(
      paidWalletRefundDue({
        id: 'ord-3',
        buyerId: 'buyer-1',
        sellerId: 'seller-1',
        paymentMethod: 'WALLET',
        paymentStatus: 'PENDING',
        codAmountIqd: 25000
      }),
      0
    );
    assert.equal(
      paidWalletRefundDue({
        id: 'ord-4',
        buyerId: null,
        sellerId: 'seller-1',
        paymentMethod: 'WALLET',
        paymentStatus: 'PAID',
        codAmountIqd: 25000
      }),
      0
    );
  });
});
