import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { codStockHeld, stockLinesFromMeta } from './stockMeta.js';

describe('COD stock hold metadata', () => {
  it('keeps the purchased variant on each checkout line', () => {
    const lines = stockLinesFromMeta({
      lines: [
        { productId: 'p1', variantId: 'sku-blue', quantity: 2 },
        { productId: 'p2', quantity: 1 }
      ]
    });
    assert.deepEqual(lines, [
      { productId: 'p1', quantity: 2, variantId: 'sku-blue' },
      { productId: 'p2', quantity: 1, variantId: null }
    ]);
  });

  it('reads items when lines are absent', () => {
    const lines = stockLinesFromMeta({
      items: [{ productId: 'p9', variantId: 'sku-9', quantity: 3 }]
    });
    assert.equal(lines[0]?.variantId, 'sku-9');
    assert.equal(lines[0]?.quantity, 3);
  });

  it('treats only an explicit hold flag as reserved COD stock', () => {
    assert.equal(codStockHeld({ codStockHeld: true }), true);
    assert.equal(codStockHeld({ lines: [] }), false);
    assert.equal(codStockHeld(null), false);
  });
});
