import assert from 'node:assert/strict';
import {
  sha256,
  timingSafeEqualStr,
  FAIL_THRESHOLD,
  IDLE_MS,
  ABSOLUTE_MS,
  MFA_GRACE_MS
} from '../src/services/sellerSecurityService.js';

assert.equal(sha256('abc').length, 64);
assert.equal(timingSafeEqualStr('x', 'x'), true);
assert.equal(timingSafeEqualStr('x', 'y'), false);
assert.equal(FAIL_THRESHOLD, 5);
assert.ok(IDLE_MS < ABSOLUTE_MS);
assert.ok(MFA_GRACE_MS > IDLE_MS);
console.log('sellerSecurityService smoke OK');
