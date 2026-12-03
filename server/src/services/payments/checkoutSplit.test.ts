import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { requiresSingleSellerCheckout } from './checkoutSplit.js';

describe('requiresSingleSellerCheckout', () => {
  it('keeps wallet pay on one supplier, same as the online wallets', () => {
    for (const method of ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY', 'WALLET']) {
      assert.equal(requiresSingleSellerCheckout(method), true);
    }
  });

  it('still allows a mixed cart for cash on delivery', () => {
    assert.equal(requiresSingleSellerCheckout('COD'), false);
    assert.equal(requiresSingleSellerCheckout(''), false);
  });
});
