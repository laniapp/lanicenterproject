import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  OPS_OWNER_EMAILS,
  bothOwnersApproved,
  isOpsOwnerEmail,
  isOpsWorkerArea,
  normalizeOpsEmail,
  opsSessionAllowed,
  parseReactivatePending,
  recordReactivateApproval,
} from './opsPrincipals.js';

describe('opsPrincipals', () => {
  it('allowlists Rand/Shankar plus publish-lane seed admins', () => {
    assert.equal(OPS_OWNER_EMAILS.length, 2);
    assert.equal(isOpsOwnerEmail('rand.bahadinpsn@gmail.com'), true);
    assert.equal(isOpsOwnerEmail('ShankarMardan2@gmail.com'), true);
    assert.equal(isOpsOwnerEmail('admin@lanicenter.com'), true);
    assert.equal(isOpsOwnerEmail('test-admin@lanicenter.com'), true);
    assert.equal(isOpsOwnerEmail('admin@lanicenter.local'), false);
    assert.equal(isOpsOwnerEmail('qa-admin-smoke@lanicenter.local'), false);
    assert.equal(isOpsOwnerEmail(''), false);
  });

  it('opsSessionAllowed requires active OWNER allowlist email', () => {
    assert.equal(
      opsSessionAllowed({
        email: 'rand.bahadinpsn@gmail.com',
        role: 'OWNER',
        isActive: true,
      }),
      true
    );
    assert.equal(
      opsSessionAllowed({
        email: 'shankarmardan2@gmail.com',
        role: 'OWNER',
        isActive: true,
      }),
      true
    );
    assert.equal(
      opsSessionAllowed({
        email: 'rand.bahadinpsn@gmail.com',
        role: 'OWNER',
        isActive: false,
      }),
      false
    );
    assert.equal(
      opsSessionAllowed({
        email: 'rand.bahadinpsn@gmail.com',
        role: 'STAFF',
        isActive: true,
      }),
      false
    );
    assert.equal(
      opsSessionAllowed({
        email: 'admin@lanicenter.local',
        role: 'OWNER',
        isActive: true,
      }),
      false
    );
    assert.equal(
      opsSessionAllowed({
        email: 'qa-admin-smoke@lanicenter.local',
        role: 'STAFF',
        isActive: true,
      }),
      false
    );
  });

  it('bothOwnersApproved needs both after latest deactivate', () => {
    const pending = {
      deactivatedAt: '2026-10-13T00:00:00.000Z',
      deactivatedByEmail: 'rand.bahadinpsn@gmail.com',
      approvals: [{ email: 'rand.bahadinpsn@gmail.com', at: '2026-10-13T01:00:00.000Z' }],
    };
    assert.equal(bothOwnersApproved(pending), false);
    const withBoth = recordReactivateApproval(pending, 'shankarmardan2@gmail.com');
    assert.equal(bothOwnersApproved(withBoth), true);
    assert.equal(bothOwnersApproved(null), false);
  });

  it('parseReactivatePending is resilient', () => {
    assert.equal(parseReactivatePending(undefined), null);
    assert.equal(parseReactivatePending('not-json'), null);
    const ok = parseReactivatePending(
      JSON.stringify({
        deactivatedAt: 't',
        deactivatedByEmail: 'Rand.Bahadinpsn@gmail.com',
        approvals: [{ email: 'SHANKARMARDAN2@GMAIL.COM', at: 'u' }],
      })
    );
    assert.equal(ok?.deactivatedByEmail, 'rand.bahadinpsn@gmail.com');
    assert.equal(ok?.approvals[0]?.email, 'shankarmardan2@gmail.com');
  });

  it('worker areas are the four hire-ready surfaces only', () => {
    assert.equal(isOpsWorkerArea('buyer'), true);
    assert.equal(isOpsWorkerArea('supplier'), true);
    assert.equal(isOpsWorkerArea('admin'), true);
    assert.equal(isOpsWorkerArea('register'), true);
    assert.equal(isOpsWorkerArea('server'), false);
    assert.equal(isOpsWorkerArea('ops'), false);
    assert.equal(isOpsWorkerArea('deploy'), false);
  });

  it('normalizeOpsEmail trims and lowercases', () => {
    assert.equal(normalizeOpsEmail('  Rand@X.COM '), 'rand@x.com');
  });
});
