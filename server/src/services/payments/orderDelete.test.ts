import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { decideOrderDelete, linesForOrderDelete } from './orderDelete.js';

describe('decideOrderDelete', () => {
  it('releases the reserved SKU when a pending wallet order is deleted', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'PENDING',
      paymentMethod: 'WALLET',
      hasSettlement: false,
      lines: [
        { productId: 'p1', variantId: 'v-bought', quantity: 2, isDropship: false },
        { productId: 'p2', variantId: 'v-drop', quantity: 1, isDropship: true }
      ]
    });
    assert.deepEqual(decision, {
      action: 'delete',
      release: [{ productId: 'p1', quantity: 2, variantId: 'v-bought' }]
    });
  });

  it('releases a pending card checkout and keeps the variant id', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'PENDING',
      paymentMethod: 'FASTPAY',
      hasSettlement: false,
      lines: [{ productId: 'p1', variantId: 'sku-9', quantity: 1 }]
    });
    assert.equal(decision.action, 'delete');
    if (decision.action !== 'delete') return;
    assert.deepEqual(decision.release, [
      { productId: 'p1', quantity: 1, variantId: 'sku-9' }
    ]);
  });

  it('refuses to delete a paid order', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'PAID',
      paymentMethod: 'WALLET',
      hasSettlement: false,
      lines: [{ productId: 'p1', quantity: 1, variantId: 'v1' }]
    });
    assert.deepEqual(decision, { action: 'refuse', reason: 'paid' });
  });

  it('refuses to delete an order that already has escrow', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'NOT_REQUIRED',
      paymentMethod: 'COD',
      hasSettlement: true,
      lines: []
    });
    assert.deepEqual(decision, { action: 'refuse', reason: 'settlement' });
  });

  it('deletes an unpaid cash order without a hold and leaves stock alone', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'NOT_REQUIRED',
      paymentMethod: 'COD',
      hasSettlement: false,
      lines: [{ productId: 'p1', quantity: 3, variantId: 'v1' }]
    });
    assert.deepEqual(decision, { action: 'delete', release: [] });
  });

  it('releases a reserved COD hold when the unpaid cash order is deleted', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'NOT_REQUIRED',
      paymentMethod: 'COD',
      status: 'PENDING',
      paymentMeta: { codStockHeld: true },
      hasSettlement: false,
      lines: [{ productId: 'p1', quantity: 3, variantId: 'v1' }]
    });
    assert.deepEqual(decision, {
      action: 'delete',
      release: [{ productId: 'p1', quantity: 3, variantId: 'v1' }]
    });
  });

  it('does not release a COD hold that cancel already closed', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'NOT_REQUIRED',
      paymentMethod: 'COD',
      status: 'CANCELLED',
      paymentMeta: { codStockHeld: true, stockClosedAt: '2026-12-30T00:00:00.000Z' },
      hasSettlement: false,
      lines: [{ productId: 'p1', quantity: 3, variantId: 'v1' }]
    });
    assert.deepEqual(decision, { action: 'delete', release: [] });
  });

  it('does not release stock that a failed payment already returned', () => {
    const decision = decideOrderDelete({
      paymentStatus: 'FAILED',
      paymentMethod: 'ZAIN',
      hasSettlement: false,
      lines: [{ productId: 'p1', quantity: 1, variantId: 'v1' }]
    });
    assert.deepEqual(decision, { action: 'delete', release: [] });
  });
});

describe('linesForOrderDelete', () => {
  it('prefers checkout meta so dropship lines are not released', () => {
    const lines = linesForOrderDelete({
      lines: [{ productId: 'from-table', quantity: 4, variantId: 'table-sku' }],
      paymentMeta: {
        lines: [{ productId: 'from-meta', quantity: 1, variantId: 'meta-sku', isDropship: true }]
      }
    });
    assert.equal(lines.length, 1);
    assert.equal(lines[0].productId, 'from-meta');
    assert.equal(lines[0].isDropship, true);
  });
});
