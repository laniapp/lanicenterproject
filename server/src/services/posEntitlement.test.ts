import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  PLATFORM_INTERNAL_SELLER_ID,
  POS_ENTITLEMENT_GRACE_DAYS,
  isPosSuperAdminRole,
  isTruthySetting,
  posEnabledSettingKey,
} from './posEntitlement.js';

describe('posEntitlement', () => {
  it('uses fixed 7-day grace constant', () => {
    assert.equal(POS_ENTITLEMENT_GRACE_DAYS, 7);
  });

  it('builds platform-only setting key', () => {
    assert.equal(posEnabledSettingKey('abc'), 'seller:abc:posEnabled');
  });

  it('parses truthy settings', () => {
    assert.equal(isTruthySetting('true'), true);
    assert.equal(isTruthySetting('TRUE'), true);
    assert.equal(isTruthySetting('false'), false);
    assert.equal(isTruthySetting(''), false);
  });

  it('allows only SUPER_ADMIN for marketplace POS login', () => {
    assert.equal(isPosSuperAdminRole('SUPER_ADMIN'), true);
    assert.equal(isPosSuperAdminRole('super_admin'), true);
    assert.equal(isPosSuperAdminRole('ADMIN'), false);
    assert.equal(isPosSuperAdminRole('SUPPORT_AGENT'), false);
  });

  it('reserves platform_internal tenant id', () => {
    assert.equal(PLATFORM_INTERNAL_SELLER_ID, 'platform_internal');
  });
});
