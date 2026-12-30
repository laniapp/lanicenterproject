import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { holdLinesFromMeta, unpaidOnlineHold } from './unpaidHold.js';

describe('holdLinesFromMeta', () => {
  it('keeps the reserved SKU so a close cannot free a different variant', () => {
    const lines = holdLinesFromMeta({
      lines: [{ productId: 'p1', variantId: 'sku-b', quantity: 2 }]
    });
    assert.deepEqual(lines, [{ productId: 'p1', quantity: 2, variantId: 'sku-b' }]);
  });

  it('reads items when lines are missing', () => {
    const lines = holdLinesFromMeta({
      items: [{ productId: 'p2', quantity: 1 }]
    });
    assert.equal(lines[0]?.productId, 'p2');
    assert.equal(lines[0]?.variantId, null);
  });
});

describe('unpaidOnlineHold', () => {
  it('is true only while an online payment is still pending', () => {
    assert.equal(unpaidOnlineHold({ paymentMethod: 'FIB', paymentStatus: 'PENDING' }), true);
    assert.equal(unpaidOnlineHold({ paymentMethod: 'FIB', paymentStatus: 'CANCELLED' }), false);
    assert.equal(unpaidOnlineHold({ paymentMethod: 'COD', paymentStatus: 'PENDING' }), false);
    assert.equal(unpaidOnlineHold({ paymentMethod: 'WALLET', paymentStatus: 'PENDING' }), false);
  });
});
