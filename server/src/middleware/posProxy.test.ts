import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import type { Request } from 'express';
import { isPosClientAllowed } from './posProxy.js';

function fakeReq(headers: Record<string, string>): Request {
  return { headers } as unknown as Request;
}

describe('isPosClientAllowed (api.lanicenter.com/api/pos gate)', () => {
  it('rejects bare browser-style navigations (no client markers)', () => {
    assert.equal(isPosClientAllowed(fakeReq({})), false);
    assert.equal(
      isPosClientAllowed(
        fakeReq({
          accept: 'text/html,application/xhtml+xml',
          'sec-fetch-mode': 'navigate',
          'sec-fetch-dest': 'document',
        })
      ),
      false
    );
  });

  it('allows Flutter-like login (Content-Type JSON only)', () => {
    assert.equal(
      isPosClientAllowed(
        fakeReq({ 'content-type': 'application/json; charset=utf-8' })
      ),
      true
    );
  });

  it('allows Accept JSON, X-Client, Authorization, and LaniCenter-POS UA', () => {
    assert.equal(
      isPosClientAllowed(fakeReq({ accept: 'application/json' })),
      true
    );
    assert.equal(
      isPosClientAllowed(fakeReq({ 'x-client': 'LaniCenter-POS' })),
      true
    );
    assert.equal(
      isPosClientAllowed(fakeReq({ authorization: 'Bearer tok' })),
      true
    );
    assert.equal(
      isPosClientAllowed(fakeReq({ 'user-agent': 'LaniCenter-POS' })),
      true
    );
  });

  it('still blocks HTML navigations even if Content-Type sneaks in', () => {
    assert.equal(
      isPosClientAllowed(
        fakeReq({
          accept: 'text/html',
          'content-type': 'application/json',
          'sec-fetch-mode': 'navigate',
        })
      ),
      false
    );
  });
});
