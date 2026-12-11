import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  activePaidMembershipWhere,
  nextRenewedTerm,
  resolveMembershipClaim,
} from './membershipRenew.js';

const day = 86400_000;

describe('activePaidMembershipWhere', () => {
  it('finds an active Pro membership, not only Plus', () => {
    const now = new Date('2026-12-11T00:00:00.000Z');
    const where = activePaidMembershipWhere('buyer-1', now);
    assert.equal(where.buyerId, 'buyer-1');
    assert.equal(where.isActive, true);
    assert.deepEqual(where.endsAt, { gte: now });
    assert.ok(where.plan.in.includes('PRO'));
    assert.ok(where.plan.in.includes('PLUS'));
  });
});

describe('nextRenewedTerm', () => {
  it('keeps the unused Pro days when the buyer pays for another month', () => {
    const now = new Date('2026-12-11T00:00:00.000Z');
    const existingEndsAt = new Date(now.getTime() + 20 * day);
    const term = nextRenewedTerm({
      existingEndsAt,
      existingPlan: 'PRO',
      plan: 'PRO',
      days: 30,
      now,
    });
    assert.equal(term.plan, 'PRO');
    assert.equal(term.endsAt.getTime(), existingEndsAt.getTime() + 30 * day);
  });

  it('upgrades Plus to Pro without dropping the days already paid', () => {
    const now = new Date('2026-12-11T00:00:00.000Z');
    const existingEndsAt = new Date(now.getTime() + 10 * day);
    const term = nextRenewedTerm({
      existingEndsAt,
      existingPlan: 'PLUS',
      plan: 'PRO',
      days: 30,
      now,
    });
    assert.equal(term.plan, 'PRO');
    assert.equal(term.endsAt.getTime(), existingEndsAt.getTime() + 30 * day);
  });
});

describe('resolveMembershipClaim', () => {
  it('activates only the call that changed the purchase to paid', () => {
    assert.deepEqual(resolveMembershipClaim(1, 'PAID'), { ok: true, already: false });
    assert.deepEqual(resolveMembershipClaim(0, 'PAID'), { ok: true, already: true });
  });

  it('does not treat a lost race against a failure as a second membership', () => {
    assert.deepEqual(resolveMembershipClaim(0, 'EXPIRED'), {
      ok: false,
      reason: 'status_EXPIRED',
    });
  });
});
