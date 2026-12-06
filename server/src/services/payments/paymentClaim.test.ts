import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { resolvePaidClaim } from './paymentClaim.js';

describe('resolvePaidClaim', () => {
  it('lets only the row that flipped to PAID deduct stock and credit the seller', () => {
    const winner = resolvePaidClaim(1, 'PAID');
    const loser = resolvePaidClaim(0, 'PAID');
    assert.deepEqual(winner, { ok: true, already: false });
    assert.deepEqual(loser, { ok: true, already: true });
    assert.equal(winner.already, false);
    assert.equal(loser.already, true);
  });

  it('does not treat a lost race against a failure as a second payment', () => {
    assert.deepEqual(resolvePaidClaim(0, 'FAILED'), {
      ok: false,
      reason: 'status_FAILED'
    });
    assert.deepEqual(resolvePaidClaim(0, undefined), {
      ok: false,
      reason: 'status_unknown'
    });
  });

  it('ignores a count other than one', () => {
    const doubled = resolvePaidClaim(2, 'PAID');
    assert.equal(doubled.ok, true);
    if (doubled.ok) assert.equal(doubled.already, true);
    const won = resolvePaidClaim('1', 'PENDING');
    assert.equal(won.ok, true);
    if (won.ok) assert.equal(won.already, false);
  });
});
