/**
 * Smoke checks for platform finance permission helpers.
 * Run: npx tsx src/modules/platformShared.test.ts
 */
import assert from 'node:assert/strict';
import { platformHasPermission } from './platformShared.js';

function fakeReq(role: string, permissions: string[] = []) {
  return { PlatformOperator: { id: '1', role, permissions } } as any;
}

assert.equal(platformHasPermission(fakeReq('OWNER'), 'money.write'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'money.read'), true);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'money.write'), false);
assert.equal(
  platformHasPermission(fakeReq('STAFF', ['money.write']), 'money.write'),
  true
);
assert.equal(platformHasPermission(fakeReq('STAFF'), 'orders.write'), true);
console.log('platformShared permission checks ok');
