import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { buyerAccessTokenStampOk, passwordSessionStamp } from './sessionCookies.js';

describe('buyer password session stamp', () => {
  it('rejects a missing stamp so a stolen access token dies after reset', () => {
    const hash = '$2b$12$abcdefghijklmnopqrstuv';
    assert.equal(buyerAccessTokenStampOk(undefined, hash), false);
    assert.equal(buyerAccessTokenStampOk('', hash), false);
  });

  it('accepts only the stamp for the current password hash', () => {
    const oldHash = '$2b$12$oldpasswordhashvaluexxxx';
    const newHash = '$2b$12$newpasswordhashvaluexxxx';
    const oldStamp = passwordSessionStamp(oldHash);
    assert.equal(buyerAccessTokenStampOk(oldStamp, oldHash), true);
    assert.equal(buyerAccessTokenStampOk(oldStamp, newHash), false);
    assert.equal(buyerAccessTokenStampOk(passwordSessionStamp(newHash), newHash), true);
  });

  it('treats a Google-only account with no password hash as a stable empty stamp', () => {
    const stamp = passwordSessionStamp('');
    assert.equal(buyerAccessTokenStampOk(stamp, null), true);
    assert.equal(buyerAccessTokenStampOk(stamp, ''), true);
  });
});
