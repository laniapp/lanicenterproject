import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { reserveLinesFromPaymentMeta } from './reserveLines.js';

describe('reserveLinesFromPaymentMeta', () => {
  it('keeps the variant that was reserved when the buyer cancels', () => {
    const lines = reserveLinesFromPaymentMeta({
      lines: [
        { productId: 'prod-1', variantId: 'sku-first', quantity: 1 },
        { productId: 'prod-1', variantId: 'sku-bought', quantity: 2 }
      ]
    });
    assert.deepEqual(lines, [
      { productId: 'prod-1', variantId: 'sku-first', quantity: 1 },
      { productId: 'prod-1', variantId: 'sku-bought', quantity: 2 }
    ]);
  });

  it('prefers items and drops rows with no product', () => {
    const lines = reserveLinesFromPaymentMeta({
      items: [{ productId: 'prod-2', variantId: 'sku-b', quantity: 3 }],
      lines: [{ productId: 'prod-ignored', variantId: 'sku-a', quantity: 1 }]
    });
    assert.deepEqual(lines, [
      { productId: 'prod-2', variantId: 'sku-b', quantity: 3 }
    ]);
  });

  it('leaves variantId empty when the stored line has none', () => {
    const lines = reserveLinesFromPaymentMeta({
      lines: [{ productId: 'prod-3', quantity: 0 }, { quantity: 4 }]
    });
    assert.deepEqual(lines, [
      { productId: 'prod-3', variantId: null, quantity: 1 }
    ]);
  });
});
