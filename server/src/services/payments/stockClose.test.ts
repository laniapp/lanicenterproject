import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { linesFromOrder, stockCloseAction } from './stockClose.js';

describe('stockCloseAction', () => {
  it('restocks a paid online or wallet order', () => {
    assert.equal(stockCloseAction({ paymentMethod: 'FIB', paymentStatus: 'PAID' }), 'restock');
    assert.equal(stockCloseAction({ paymentMethod: 'WALLET', paymentStatus: 'PAID' }), 'restock');
  });

  it('releases an unpaid online hold and leaves an open cash-on-delivery order alone', () => {
    assert.equal(stockCloseAction({ paymentMethod: 'QI', paymentStatus: 'PENDING' }), 'release');
    assert.equal(stockCloseAction({ paymentMethod: 'COD', paymentStatus: 'NOT_REQUIRED' }), 'none');
    assert.equal(
      stockCloseAction({
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        status: 'PENDING',
        paymentMeta: { codStockHeld: true }
      }),
      'none'
    );
  });

  it('releases an undelivered COD hold and restocks a delivered COD return', () => {
    assert.equal(
      stockCloseAction({
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        status: 'FAILED',
        paymentMeta: { codStockHeld: true }
      }),
      'release'
    );
    assert.equal(
      stockCloseAction({
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        status: 'CANCELLED',
        paymentMeta: { codStockHeld: true }
      }),
      'release'
    );
    assert.equal(
      stockCloseAction({
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        status: 'RETURNED',
        paymentMeta: {
          codStockHeld: true,
          timeline: [{ status: 'DELIVERED' }, { status: 'RETURNED' }]
        }
      }),
      'restock'
    );
    assert.equal(
      stockCloseAction({
        paymentMethod: 'COD',
        paymentStatus: 'NOT_REQUIRED',
        status: 'RETURNED',
        paymentMeta: { codStockHeld: true, stockClosedAt: '2026-12-30T00:00:00.000Z' }
      }),
      'none'
    );
  });
});

describe('linesFromOrder', () => {
  it('prefers stored order lines and keeps the purchased SKU', () => {
    const lines = linesFromOrder({
      lines: [{ productId: 'p1', variantId: 'sku-b', quantity: 2 }],
      paymentMeta: { lines: [{ productId: 'p1', variantId: 'sku-a', quantity: 9 }] }
    });
    assert.deepEqual(lines, [{ productId: 'p1', quantity: 2, variantId: 'sku-b' }]);
  });

  it('falls back to payment meta when order lines are missing', () => {
    const lines = linesFromOrder({
      lines: [],
      paymentMeta: { lines: [{ productId: 'p2', quantity: 1, variantId: 'sku-c' }] }
    });
    assert.deepEqual(lines, [{ productId: 'p2', quantity: 1, variantId: 'sku-c' }]);
  });
});
