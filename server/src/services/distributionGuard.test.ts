import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'crypto';
import type { Request, Response } from 'express';
import { ENV } from '../config/env.js';
import { rejectUnofficialBuild } from './distributionGuard.js';

process.env.LANI_DISTRIBUTION_GUARD = 'strict';

type Sent = { status: number; body: { errorKey?: string } | null };

function fakeRes(): Response & { sent: Sent } {
  const sent: Sent = { status: 0, body: null };
  const res = {
    sent,
    setHeader() {
      return res;
    },
    status(code: number) {
      sent.status = code;
      return res;
    },
    json(body: Sent['body']) {
      sent.body = body;
      return res;
    },
  };
  return res as unknown as Response & { sent: Sent };
}

function fakeReq(fields: {
  headers: Record<string, string>;
  path: string;
  baseUrl?: string;
  originalUrl?: string;
}): Request {
  return fields as unknown as Request;
}

function ticketFor(client: string, pkg: string): string {
  const exp = Math.floor(Date.now() / 1000) + 120;
  const mac = crypto
    .createHmac('sha256', ENV.JWT_SECRET)
    .update(`${client}|${pkg}|${exp}`)
    .digest('base64url');
  return `v1.${exp}.${mac}`;
}

const buyerHeaders = {
  'x-client': 'lanicenter-flutter',
  'x-platform': 'android',
  'user-agent': 'Dart/3.0 (dart:io)',
};

describe('rejectUnofficialBuild', () => {
  it('lets an Android app reach ticket issuance when Express strips /api', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: buyerHeaders,
        baseUrl: '/api',
        path: '/device/distribution',
        originalUrl: '/api/device/distribution',
      }),
      res
    );
    assert.equal(blocked, false);
    assert.equal(res.sent.status, 0);
  });

  it('lets an Android app reach device attest on the same mount', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: buyerHeaders,
        baseUrl: '/api',
        path: '/device/attest',
        originalUrl: '/api/device/attest?x=1',
      }),
      res
    );
    assert.equal(blocked, false);
    assert.equal(res.sent.status, 0);
  });

  it('blocks an Android storefront call that has no ticket', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: buyerHeaders,
        baseUrl: '/api',
        path: '/storefront/home',
        originalUrl: '/api/storefront/home',
      }),
      res
    );
    assert.equal(blocked, true);
    assert.equal(res.sent.status, 403);
    assert.equal(res.sent.body?.errorKey, 'distribution_blocked');
  });

  it('allows an Android storefront call that carries a valid ticket', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: {
          ...buyerHeaders,
          'x-distribution': ticketFor('lanicenter-flutter', 'com.lanicenter.app'),
        },
        baseUrl: '/api',
        path: '/storefront/home',
        originalUrl: '/api/storefront/home',
      }),
      res
    );
    assert.equal(blocked, false);
    assert.equal(res.sent.status, 0);
  });

  it('does not require a Play ticket from desktop POS', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: {
          'x-client': 'LaniCenter-POS',
          'user-agent': 'LaniCenter-POS',
        },
        baseUrl: '/api',
        path: '/pos/auth/login',
        originalUrl: '/api/pos/auth/login',
      }),
      res
    );
    assert.equal(blocked, false);
    assert.equal(res.sent.status, 0);
  });

  it('still blocks Android POS until it has a ticket', async () => {
    const res = fakeRes();
    const blocked = await rejectUnofficialBuild(
      fakeReq({
        headers: {
          'x-client': 'LaniCenter-POS',
          'x-platform': 'android',
          'user-agent': 'LaniCenter-POS',
        },
        baseUrl: '/api',
        path: '/pos/sync',
        originalUrl: '/api/pos/sync',
      }),
      res
    );
    assert.equal(blocked, true);
    assert.equal(res.sent.status, 403);
  });
});
