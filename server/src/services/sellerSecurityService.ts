/**
 * Google-style seller security primitives:
 * - hashed opaque sessions + CSRF secrets
 * - trusted devices
 * - durable auth challenges
 * - failed-login counters (audit only — password login is not IP/account rate-limited;
 *   phone OTP uses authLimiter + OTPIQ/app limits)
 */
import crypto from 'crypto';
import { prisma } from '../db.js';

import { SESSION_ABSOLUTE_MS, SESSION_IDLE_MS } from '../config/sessionTtl.js';

export const IDLE_MS = SESSION_IDLE_MS;
export const ABSOLUTE_MS = SESSION_ABSOLUTE_MS;
export const TRUSTED_DEVICE_MS = 30 * 24 * 60 * 60 * 1000;
export const MFA_GRACE_MS = 7 * 24 * 60 * 60 * 1000;
export const LOCKOUT_WINDOW_MS = 15 * 60 * 1000;
export const LOCKOUT_SHORT_MS = 15 * 60 * 1000;
export const LOCKOUT_LONG_MS = 60 * 60 * 1000;
export const FAIL_THRESHOLD = 5;
export const CHALLENGE_TTL_MS = 10 * 60 * 1000;
export const DEVICE_OTP_TTL_MS = 10 * 60 * 1000;

export type ChallengeKind =
  | 'MFA_LOGIN'
  | 'NEW_DEVICE'
  | 'PASSKEY_REG'
  | 'PASSKEY_AUTH'
  | 'TOTP_ENROLL'
  | 'PHONE_CHANGE'
  | 'ENABLE_2FA';

export const sha256 = (value: string) =>
  crypto.createHash('sha256').update(String(value || '')).digest('hex');

export const randomToken = (bytes = 32) => crypto.randomBytes(bytes).toString('base64url');

export const timingSafeEqualStr = (a: string, b: string) => {
  const aa = Buffer.from(String(a || ''));
  const bb = Buffer.from(String(b || ''));
  if (aa.length !== bb.length) return false;
  return crypto.timingSafeEqual(aa, bb);
};

export const hashDeviceId = (raw: string | null | undefined) => {
  const v = String(raw || '').trim();
  return v ? sha256(v) : null;
};

export const hasMfaOrPasskey = async (sellerStaffId: string) => {
  const staff = await (prisma as any).sellerStaff.findUnique({
    where: { id: sellerStaffId },
    select: { mfaEnabled: true, _count: { select: { passkeys: true } } }
  });
  if (!staff) return false;
  return Boolean(staff.mfaEnabled) || Number(staff._count?.passkeys || 0) > 0;
};

export const ensureMfaGrace = async (sellerStaffId: string) => {
  const staff = await (prisma as any).sellerStaff.findUnique({
    where: { id: sellerStaffId },
    select: { id: true, mfaRequiredAfter: true, mfaEnabled: true, _count: { select: { passkeys: true } } }
  });
  if (!staff) return null;
  const enrolled = Boolean(staff.mfaEnabled) || Number(staff._count?.passkeys || 0) > 0;
  if (enrolled) {
    if (staff.mfaRequiredAfter) {
      await (prisma as any).sellerStaff.update({
        where: { id: sellerStaffId },
        data: { mfaRequiredAfter: null }
      });
    }
    return { enrolled: true, mfaRequiredAfter: null as Date | null, blocked: false, daysLeft: null as number | null };
  }
  let after: Date | null = staff.mfaRequiredAfter ? new Date(staff.mfaRequiredAfter) : null;
  if (!after) {
    after = new Date(Date.now() + MFA_GRACE_MS);
    await (prisma as any).sellerStaff.update({
      where: { id: sellerStaffId },
      data: { mfaRequiredAfter: after }
    });
  }
  const blocked = after.getTime() <= Date.now();
  const daysLeft = blocked ? 0 : Math.ceil((after.getTime() - Date.now()) / (24 * 60 * 60 * 1000));
  return { enrolled: false, mfaRequiredAfter: after, blocked, daysLeft };
};

export const createAuthChallenge = async (opts: {
  sellerStaffId?: string | null;
  purpose: ChallengeKind;
  secret: string;
  meta?: Record<string, unknown> | null;
  ttlMs?: number;
  maxAttempts?: number;
}) => {
  const challengeKey = randomToken(24);
  const expiresAt = new Date(Date.now() + (opts.ttlMs ?? CHALLENGE_TTL_MS));
  await (prisma as any).sellerAuthChallenge.create({
    data: {
      id: crypto.randomUUID(),
      sellerStaffId: opts.sellerStaffId || null,
      purpose: opts.purpose,
      challengeKey,
      secretHash: sha256(opts.secret),
      meta: opts.meta || undefined,
      maxAttempts: opts.maxAttempts ?? 5,
      expiresAt
    }
  });
  return { challengeKey, expiresAt };
};

export const loadAuthChallenge = async (challengeKey: string, purpose?: ChallengeKind) => {
  const row = await (prisma as any).sellerAuthChallenge.findUnique({ where: { challengeKey } });
  if (!row) return null;
  if (purpose && row.purpose !== purpose) return null;
  if (row.consumedAt) return null;
  if (new Date(row.expiresAt).getTime() <= Date.now()) return null;
  return row as {
    id: string;
    sellerStaffId: string | null;
    purpose: ChallengeKind;
    challengeKey: string;
    secretHash: string;
    meta: any;
    attempts: number;
    maxAttempts: number;
    expiresAt: Date;
  };
};

export const consumeAuthChallenge = async (challengeKey: string, secret: string) => {
  const row = await loadAuthChallenge(challengeKey);
  if (!row) return { ok: false as const, reason: 'invalid' };
  if (row.attempts >= row.maxAttempts) return { ok: false as const, reason: 'locked' };
  const match = timingSafeEqualStr(row.secretHash, sha256(secret));
  if (!match) {
    await (prisma as any).sellerAuthChallenge.update({
      where: { challengeKey },
      data: { attempts: { increment: 1 } }
    });
    return { ok: false as const, reason: 'mismatch', row };
  }
  await (prisma as any).sellerAuthChallenge.update({
    where: { challengeKey },
    data: { consumedAt: new Date() }
  });
  return { ok: true as const, row };
};

export const bumpChallengeAttempt = async (challengeKey: string) => {
  await (prisma as any).sellerAuthChallenge.update({
    where: { challengeKey },
    data: { attempts: { increment: 1 } }
  }).catch(() => null);
};

export const createSecuritySession = async (opts: {
  sellerStaffId: string;
  sellerId?: string | null;
  deviceIdHash?: string | null;
  deviceLabel?: string | null;
  ipAddress?: string | null;
  userAgent?: string | null;
  mfaVerifiedAt?: Date | null;
  deviceVerifiedAt?: Date | null;
  withCsrf?: boolean;
}) => {
  const sessionId = randomToken(32);
  const csrfSecret = opts.withCsrf === false ? null : randomToken(32);
  const now = Date.now();
  const row = await (prisma as any).sellerSecuritySession.create({
    data: {
      id: crypto.randomUUID(),
      sellerStaffId: opts.sellerStaffId,
      sellerId: opts.sellerId || null,
      sessionIdHash: sha256(sessionId),
      csrfSecretHash: csrfSecret ? sha256(csrfSecret) : null,
      deviceIdHash: opts.deviceIdHash || null,
      deviceLabel: opts.deviceLabel || null,
      ipAddress: opts.ipAddress || null,
      userAgent: (opts.userAgent || '').slice(0, 280) || null,
      mfaVerifiedAt: opts.mfaVerifiedAt || null,
      deviceVerifiedAt: opts.deviceVerifiedAt || null,
      absoluteExpiresAt: new Date(now + ABSOLUTE_MS),
      idleExpiresAt: new Date(now + IDLE_MS),
      lastSeenAt: new Date(now)
    }
  });
  return { sessionId, csrfSecret, row };
};

export const findLiveSessionByRawId = async (sessionId: string) => {
  if (!sessionId) return null;
  const row = await (prisma as any).sellerSecuritySession.findUnique({
    where: { sessionIdHash: sha256(sessionId) }
  });
  if (!row || row.revokedAt) return null;
  const now = Date.now();
  if (new Date(row.absoluteExpiresAt).getTime() <= now) return null;
  if (new Date(row.idleExpiresAt).getTime() <= now) return null;
  return row;
};

export const touchSession = async (sessionRowId: string) => {
  const now = Date.now();
  await (prisma as any).sellerSecuritySession.update({
    where: { id: sessionRowId },
    data: {
      lastSeenAt: new Date(now),
      idleExpiresAt: new Date(now + IDLE_MS)
    }
  }).catch(() => null);
};

export const rotateSession = async (oldSessionId: string, opts: {
  sellerStaffId: string;
  sellerId?: string | null;
  deviceIdHash?: string | null;
  deviceLabel?: string | null;
  ipAddress?: string | null;
  userAgent?: string | null;
  mfaVerifiedAt?: Date | null;
  deviceVerifiedAt?: Date | null;
  withCsrf?: boolean;
}) => {
  const old = await findLiveSessionByRawId(oldSessionId);
  if (old) {
    await (prisma as any).sellerSecuritySession.update({
      where: { id: old.id },
      data: { revokedAt: new Date(), revokeReason: 'rotated' }
    });
  }
  return createSecuritySession(opts);
};

export const revokeSessionByRawId = async (sessionId: string, reason = 'logout') => {
  const row = await findLiveSessionByRawId(sessionId);
  if (!row) return false;
  await (prisma as any).sellerSecuritySession.update({
    where: { id: row.id },
    data: { revokedAt: new Date(), revokeReason: reason }
  });
  return true;
};

export const revokeOtherSessions = async (sellerStaffId: string, keepSessionId?: string | null) => {
  const keepHash = keepSessionId ? sha256(keepSessionId) : null;
  await (prisma as any).sellerSecuritySession.updateMany({
    where: {
      sellerStaffId,
      revokedAt: null,
      ...(keepHash ? { NOT: { sessionIdHash: keepHash } } : {})
    },
    data: { revokedAt: new Date(), revokeReason: 'revoke_others' }
  });
};

export const revokeAllSessions = async (sellerStaffId: string, reason = 'password_change') => {
  await (prisma as any).sellerSecuritySession.updateMany({
    where: { sellerStaffId, revokedAt: null },
    data: { revokedAt: new Date(), revokeReason: reason }
  });
};

export const listActiveSessions = async (sellerStaffId: string) =>
  (prisma as any).sellerSecuritySession.findMany({
    where: {
      sellerStaffId,
      revokedAt: null,
      absoluteExpiresAt: { gt: new Date() },
      idleExpiresAt: { gt: new Date() }
    },
    orderBy: { lastSeenAt: 'desc' },
    take: 50
  });

export const findTrustedDevice = async (sellerStaffId: string, deviceIdHash: string | null) => {
  if (!deviceIdHash) return null;
  const row = await (prisma as any).sellerTrustedDevice.findUnique({
    where: { sellerStaffId_deviceIdHash: { sellerStaffId, deviceIdHash } }
  });
  if (!row || row.revokedAt) return null;
  if (new Date(row.trustedUntil).getTime() <= Date.now()) return null;
  return row;
};

export const trustDevice = async (opts: {
  sellerStaffId: string;
  deviceIdHash: string;
  label?: string | null;
  ipAddress?: string | null;
  userAgent?: string | null;
}) => {
  const trustedUntil = new Date(Date.now() + TRUSTED_DEVICE_MS);
  return (prisma as any).sellerTrustedDevice.upsert({
    where: {
      sellerStaffId_deviceIdHash: {
        sellerStaffId: opts.sellerStaffId,
        deviceIdHash: opts.deviceIdHash
      }
    },
    create: {
      id: crypto.randomUUID(),
      sellerStaffId: opts.sellerStaffId,
      deviceIdHash: opts.deviceIdHash,
      label: opts.label || null,
      ipAddress: opts.ipAddress || null,
      userAgent: (opts.userAgent || '').slice(0, 280) || null,
      trustedUntil,
      lastSeenAt: new Date()
    },
    update: {
      label: opts.label || undefined,
      ipAddress: opts.ipAddress || undefined,
      userAgent: (opts.userAgent || '').slice(0, 280) || undefined,
      trustedUntil,
      lastSeenAt: new Date(),
      revokedAt: null
    }
  });
};

export const revokeTrustedDevices = async (sellerStaffId: string, reason = 'revoke') => {
  await (prisma as any).sellerTrustedDevice.updateMany({
    where: { sellerStaffId, revokedAt: null },
    data: { revokedAt: new Date() }
  });
};

export const listTrustedDevices = async (sellerStaffId: string) =>
  (prisma as any).sellerTrustedDevice.findMany({
    where: {
      sellerStaffId,
      revokedAt: null,
      trustedUntil: { gt: new Date() }
    },
    orderBy: { lastSeenAt: 'desc' },
    take: 50
  });

/** Password login is never account-locked (OTP / signup limits live elsewhere). */
export const assertNotLocked = async (_sellerStaffId: string) => {
  return { locked: false as const, until: null as Date | null };
};

/** Count failed password attempts for audit only — never sets lockoutUntil. */
export const recordFailedAuth = async (sellerStaffId: string) => {
  const staff = await (prisma as any).sellerStaff.findUnique({
    where: { id: sellerStaffId },
    select: { failedLoginCount: true, failedLoginWindowAt: true }
  });
  if (!staff) return { locked: false as const, until: null as Date | null };
  const now = Date.now();
  const windowAt = staff.failedLoginWindowAt ? new Date(staff.failedLoginWindowAt).getTime() : 0;
  const inWindow = windowAt && now - windowAt < LOCKOUT_WINDOW_MS;
  const count = inWindow ? Number(staff.failedLoginCount || 0) + 1 : 1;
  await (prisma as any).sellerStaff.update({
    where: { id: sellerStaffId },
    data: {
      failedLoginCount: count,
      failedLoginWindowAt: inWindow ? staff.failedLoginWindowAt : new Date(now),
      lockoutUntil: null
    }
  });
  return { locked: false as const, until: null as Date | null };
};

export const clearFailedAuth = async (sellerStaffId: string) => {
  await (prisma as any).sellerStaff.update({
    where: { id: sellerStaffId },
    data: {
      failedLoginCount: 0,
      failedLoginWindowAt: null,
      lockoutUntil: null
    }
  }).catch(() => null);
};

export const GENERIC_LOGIN_ERROR = 'Invalid credentials.';
export const GENERIC_CHALLENGE_ERROR = 'Verification failed. Try again.';
export const ACCOUNT_LOCKED_ERROR = 'Too many attempts. Try again later.';
