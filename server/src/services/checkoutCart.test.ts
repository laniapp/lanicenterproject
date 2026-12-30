import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  canRestoreCartItem,
  checkoutCartLockKey,
  restoredCartQuantity
} from './checkoutCartLogic.js';

describe('checkoutCart', () => {
  it('locks one buyer cart at a time', () => {
    assert.equal(checkoutCartLockKey('buyer-1'), 'checkout:buyer-1');
    assert.equal(checkoutCartLockKey('  buyer-1  '), 'checkout:buyer-1');
  });

  it('restores only claimed rows that still have a buyer, product, and SKU', () => {
    assert.equal(
      canRestoreCartItem({
        id: '1',
        buyerId: 'b',
        productId: 'p',
        variantId: 'v',
        quantity: 2
      }),
      true
    );
    assert.equal(
      canRestoreCartItem({
        id: '2',
        buyerId: '',
        productId: 'p',
        variantId: 'v',
        quantity: 1
      }),
      false
    );
  });

  it('never restores a zero or negative quantity', () => {
    assert.equal(restoredCartQuantity(0), 1);
    assert.equal(restoredCartQuantity(-4), 1);
    assert.equal(restoredCartQuantity(3), 3);
  });
});
