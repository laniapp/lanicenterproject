import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  aiAllowance,
  higherMembershipPlan,
  membershipTierForPlanId,
  photoSearchAllowed,
} from './membershipPlan.js';

describe('membershipTierForPlanId', () => {
  it('keeps Lani Shop off the Home and Care AI tiers', () => {
    assert.equal(membershipTierForPlanId('shop_30'), 'SHOP');
    assert.equal(membershipTierForPlanId('shop_365'), 'SHOP');
    assert.equal(aiAllowance('SHOP'), 'free');
    assert.equal(photoSearchAllowed('SHOP'), false);
  });

  it('maps Home and Care, and still honors a legacy pro id', () => {
    assert.equal(membershipTierForPlanId('home_30'), 'PLUS');
    assert.equal(membershipTierForPlanId('plus_90'), 'PLUS');
    assert.equal(membershipTierForPlanId('care_365'), 'PRO');
    assert.equal(membershipTierForPlanId('pro_30'), 'PRO');
    assert.equal(aiAllowance('PLUS'), 'plus');
    assert.equal(aiAllowance('PRO'), 'pro');
    assert.equal(photoSearchAllowed('PLUS'), true);
    assert.equal(photoSearchAllowed('PRO'), true);
    assert.equal(photoSearchAllowed(null), false);
  });

  it('extends a Shop membership into Home without dropping Care', () => {
    assert.equal(higherMembershipPlan('SHOP', 'PLUS'), 'PLUS');
    assert.equal(higherMembershipPlan('SHOP', 'PRO'), 'PRO');
    assert.equal(higherMembershipPlan('PLUS', 'SHOP'), 'PLUS');
    assert.equal(higherMembershipPlan('PRO', 'SHOP'), 'PRO');
    assert.equal(higherMembershipPlan('SHOP', 'SHOP'), 'SHOP');
  });
});
