import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { redactSyncPayload, redactUserSecrets } from './userSecrets';

const HASH = '$2a$10$abcdefghijklmnopqrstuuABCDEFGHIJKLMNOPQRSTUV12';

describe('redactUserSecrets', () => {
  it('strips a plaintext password and keeps other user fields', () => {
    const out = redactUserSecrets({
      id: 'u2',
      username: 'cashier',
      password: 'till-secret',
      role: 'cashier',
    });
    assert.equal(out.password, undefined);
    assert.equal(out.password_hash, undefined);
    assert.equal(out.username, 'cashier');
    assert.equal(out.role, 'cashier');
  });

  it('keeps a bcrypt hash and still drops plaintext', () => {
    const out = redactUserSecrets({
      username: 'admin',
      password: 'owner-secret',
      password_hash: HASH,
    });
    assert.equal(out.password, undefined);
    assert.equal(out.password_hash, HASH);
  });

  it('promotes a bcrypt password field to password_hash', () => {
    const out = redactUserSecrets({
      username: 'admin',
      password: HASH,
    });
    assert.equal(out.password, undefined);
    assert.equal(out.password_hash, HASH);
  });

  it('leaves non-user payloads unchanged', () => {
    const payload = { name: 'Rice', password: 'should-stay-if-not-users' };
    assert.deepEqual(redactSyncPayload('products', payload), payload);
  });
});
