/**
 * Smoke checks for platform finance permission helpers.
 * Run: npx tsx src/modules/platformShared.test.ts
 */
import assert from 'node:assert/strict';
import { platformHasPermission } from './platformShared.js';

function fakeReq(role: string, permissions: string[] = [], isActive = true) {
  return {
    PlatformOperator: {
      id: '1',
      role,
      permissions,
      isActive,
      email: 'ops@lanicenter.com',
    },
  } as any;
}

assert.equal(platformHasPermission(fakeReq('OWNER'), 'money.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'money.read'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'money.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'catalog.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'settings.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'orders.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF', [], false), 'orders.write'), false);
console.log('platformShared permission checks ok');
