import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { calculateSettlement } from './calculate.js';

describe('calculateSettlement', () => {
  it('splits 8% fee from 10000 IQD', () => {
    const r = calculateSettlement(10000, 8);
    assert.equal(r.grossIqd, 10000);
    assert.equal(r.feePercent, 8);
    assert.equal(r.feeIqd, 800);
    assert.equal(r.netSellerIqd, 9200);
  });

  it('snapshots fee and clamps invalid percent', () => {
    assert.equal(calculateSettlement(1000, -5).feePercent, 0);
    assert.equal(calculateSettlement(1000, 150).feePercent, 100);
    assert.equal(calculateSettlement(1000, 100).netSellerIqd, 0);
  });

  it('keeps historical math independent of later fee changes', () => {
    const first = calculateSettlement(5000, 8);
    const second = calculateSettlement(5000, 10);
    assert.equal(first.netSellerIqd, 4600);
    assert.equal(second.netSellerIqd, 4500);
  });
});
