import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { decideGoogleEmailLink } from './googleEmailLink.js';

describe('decideGoogleEmailLink', () => {
  it('refuses to attach Google to a password account that claimed the email', () => {
    assert.equal(
      decideGoogleEmailLink(
        { passwordHash: 'hashed', googleSub: null },
        'google-sub-victim'
      ),
      'reject_password'
    );
  });

  it('refuses to overwrite a different Google subject on the same email', () => {
    assert.equal(
      decideGoogleEmailLink(
        { passwordHash: null, googleSub: 'google-sub-owner' },
        'google-sub-other'
      ),
      'reject_other_google'
    );
  });

  it('links a passwordless buyer row that has no Google subject yet', () => {
    assert.equal(
      decideGoogleEmailLink(
        { passwordHash: null, googleSub: null },
        'google-sub-owner'
      ),
      'link'
    );
  });
});
