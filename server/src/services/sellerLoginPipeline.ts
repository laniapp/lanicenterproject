import type { Request, Response } from 'express';
import crypto from 'crypto';
import { prisma } from '../db.js';
import { createOtpCode, sendOtpViaOtpiq, normalizeIraqPhone } from './otpService.js';
import {
  ACCOUNT_LOCKED_ERROR,
  assertNotLocked,
  clearFailedAuth,
  createAuthChallenge,
  consumeAuthChallenge,
  ensureMfaGrace,
  findTrustedDevice,
  GENERIC_LOGIN_ERROR,
  hashDeviceId,
  hasMfaOrPasskey,
  loadAuthChallenge,
  recordFailedAuth,
  trustDevice,
  DEVICE_OTP_TTL_MS
} from './sellerSecurityService.js';
import {
  setOrgSessionCookie,
  clearPlatformSessionCookie,
  passwordSessionStamp
} from '../middleware/sessionCookies.js';
import { isSellerFlutterClient } from '../middleware/sellerClientAuth.js';
import { clientIp } from '../utils/ipLookup.js';
import { ENV } from '../config/env.js';
import { listStaffStores } from './staffStores.js';
import { SESSION_JWT_TTL } from '../config/sessionTtl.js';
import jwt from 'jsonwebtoken';

export const deviceIdFromRequest = (req: Request) =>
  String(req.headers['x-device-id'] || req.body?.deviceId || '').trim();

export const parseDeviceLabel = (uaRaw: string, xClient?: string) => {
  const ua = String(uaRaw || '').trim();
  const client = String(xClient || '').trim();
  if (
    /LaniSupplier\//i.test(ua) ||
    /lanicenter-supplier-flutter/i.test(client) ||
    /^Dart\//i.test(ua) ||
    /dart:io/i.test(ua)
  ) {
    let os = 'App';
    if (/android/i.test(ua) || /android/i.test(client)) os = 'Android';
    else if (/iphone|ipad|ios/i.test(ua)) os = 'iOS';
    else if (/windows/i.test(ua)) os = 'Windows';
    else if (/mac|darwin/i.test(ua)) os = 'macOS';
    else if (/linux/i.test(ua)) os = 'Linux';
    return `Lani Supplier · ${os}`;
  }
  let browser = 'Browser';
  if (/Edg\//i.test(ua)) browser = 'Edge';
  else if (/Chrome\//i.test(ua) && !/Edg\//i.test(ua)) browser = 'Chrome';
  else if (/Firefox\//i.test(ua)) browser = 'Firefox';
  else if (/Safari\//i.test(ua) && !/Chrome/i.test(ua)) browser = 'Safari';
  let os = 'Unknown OS';
  if (/Windows/i.test(ua)) os = 'Windows';
  else if (/Mac OS X|Macintosh/i.test(ua)) os = 'macOS';
  else if (/Android/i.test(ua)) os = 'Android';
  else if (/iPhone|iPad|iOS/i.test(ua)) os = 'iOS';
  else if (/Linux/i.test(ua)) os = 'Linux';
  return `${browser} · ${os}`;
};

const maskEmail = (email: string) => {
  const [u, d] = String(email || '').split('@');
  if (!d) return '***';
  const user = u.length <= 2 ? `${u[0] || '*'}*` : `${u.slice(0, 2)}***`;
  return `${user}@${d}`;
};

const maskPhone = (phone: string) => {
  const d = String(phone || '').replace(/\D/g, '');
  if (d.length < 4) return '***';
  return `***${d.slice(-4)}`;
};

export const issueAuthToken = (user: {
  id: string;
  role: string;
  sellerId: string | null;
  passwordHash?: string | null;
  dataLane?: string | null;
}, sessionId: string) =>
  jwt.sign(
    {
      userId: user.id,
      role: user.role,
      sellerId: user.sellerId,
      dataLane: String(user.dataLane || 'PUBLIC').toUpperCase() === 'TEST' ? 'TEST' : 'PUBLIC',
      pwd: passwordSessionStamp(String(user.passwordHash || '')),
      sid: sessionId
    },
    ENV.JWT_SECRET,
    { expiresIn: SESSION_JWT_TTL }
  );

export const auditSecurity = async (
  sellerStaffId: string,
  action: string,
  req: Request,
  metadata: Record<string, unknown> = {}
) => {
  await prisma.auditLog.create({
    data: {
      sellerStaffId,
      action,
      ipAddress: clientIp(req) || '127.0.0.1',
      metadata: {
        ...metadata,
        userAgent: String(req.get('user-agent') || '').slice(0, 280)
      }
    }
  }).catch((err) => console.error('security audit failed:', err));
};

/** Start new-device OTP (phone via OTPIQ when verified; otherwise MFA-fallback trust path). */
export const beginNewDeviceChallenge = async (user: any, req: Request) => {
  const code = createOtpCode();
  const deviceRaw = deviceIdFromRequest(req);
  const deviceHash = hashDeviceId(deviceRaw);
  const { challengeKey, expiresAt } = await createAuthChallenge({
    sellerStaffId: user.id,
    purpose: 'NEW_DEVICE',
    secret: code,
    ttlMs: DEVICE_OTP_TTL_MS,
    meta: {
      deviceIdHash: deviceHash,
      email: user.email || null,
      phone: user.phoneNumber || null
    }
  });

  let channel: 'phone' | 'email_pending' | 'mfa_fallback' = 'email_pending';
  let maskedDestination = maskEmail(user.email || '');
  let delivered = false;

  if (ENV.SELLER_DEVICE_OTP && user.phoneVerified && user.phoneNumber) {
    const phone = normalizeIraqPhone(user.phoneNumber);
    try {
      const result = await sendOtpViaOtpiq(phone, code, {
        preferredProvider: 'whatsapp',
        requesterIp: clientIp(req),
        allowSms: false
      });
      delivered = Boolean(result?.delivered || result?.mock);
      channel = 'phone';
      maskedDestination = maskPhone(phone);
    } catch (err: any) {
      console.error('[device-otp] phone send failed', err?.message || err);
    }
  }

  if (!delivered && process.env.NODE_ENV !== 'production') {
    console.info(`[device-otp] staff=${user.id} code=${code} challenge=${challengeKey}`);
  }

  await auditSecurity(user.id, 'device.verify.sent', req, {
    channel,
    maskedDestination,
    delivered
  });

  // No secondary channel available → allow client to call verify with special skip after MFA.
  if (!delivered && !(user.phoneVerified && user.phoneNumber)) {
    channel = 'mfa_fallback';
  }

  return {
    requiresDeviceVerification: true,
    challengeId: challengeKey,
    channel,
    maskedDestination,
    expiresAt,
    // Only in non-prod for automated tests / local UX.
    ...(process.env.NODE_ENV !== 'production' ? { devCode: code } : {})
  };
};

export const verifyNewDeviceChallenge = async (
  challengeId: string,
  code: string,
  req: Request
) => {
  const result = await consumeAuthChallenge(challengeId, String(code || '').trim());
  if (!result.ok) return result;
  if (result.row.purpose !== 'NEW_DEVICE') return { ok: false as const, reason: 'invalid' };
  return result;
};

/**
 * After password/passkey/MFA success: check lockout, MFA enrollment, trusted device, then issue session.
 */
export const finishSellerLogin = async (user: any, req: Request, res: Response, opts: {
  mfaVerified?: boolean;
  passkeyLogin?: boolean;
} = {}) => {
  const lock = await assertNotLocked(user.id);
  if (lock.locked) {
    return res.status(429).json({
      error: ACCOUNT_LOCKED_ERROR,
      errorKey: 'err_account_locked',
      lockoutUntil: lock.until?.toISOString()
    });
  }

  const enrolled = await hasMfaOrPasskey(user.id);
  // Password login without MFA when enrolled → should have been challenged already.
  // Passkey login counts as MFA.
  const mfaVerified = Boolean(opts.mfaVerified || opts.passkeyLogin || !enrolled);

  const grace = await ensureMfaGrace(user.id);

  const deviceRaw = deviceIdFromRequest(req);
  const deviceHash = hashDeviceId(deviceRaw);
  const ua = String(req.get('user-agent') || '');
  const xClient = String(req.get('x-client') || '');
  const label = parseDeviceLabel(ua, xClient);
  const ip = clientIp(req) || '127.0.0.1';

  let deviceVerifiedAt: Date | null = null;
  if (deviceHash) {
    const trusted = await findTrustedDevice(user.id, deviceHash);
    if (trusted) {
      deviceVerifiedAt = new Date();
      await trustDevice({
        sellerStaffId: user.id,
        deviceIdHash: deviceHash,
        label,
        ipAddress: ip,
        userAgent: ua
      });
    } else if (mfaVerified) {
      // Unknown device. Paid phone OTP only when explicitly enabled (SELLER_DEVICE_OTP=1);
      // otherwise record the new device and rely on password + authenticator/passkey.
      if (ENV.SELLER_DEVICE_OTP && user.phoneVerified && user.phoneNumber) {
        const challenge = await beginNewDeviceChallenge(user, req);
        return res.json({
          status: 'ok',
          requiresDeviceVerification: true,
          challengeId: challenge.challengeId,
          channel: challenge.channel,
          maskedDestination: challenge.maskedDestination,
          expiresAt: challenge.expiresAt,
          mfaEnrollment: grace,
          ...(challenge.devCode ? { devCode: challenge.devCode } : {}),
          pendingUserId: user.id
        });
      }
      deviceVerifiedAt = new Date();
      await auditSecurity(user.id, 'device.trusted_without_secondary', req, {
        reason: ENV.SELLER_DEVICE_OTP ? 'no_verified_phone' : 'device_otp_disabled',
        label,
        ipAddress: ip
      });
    }
  } else if (mfaVerified) {
    // No device id from client — still allow login but do not trust a device.
    deviceVerifiedAt = null;
  }

  return issueSessionResponse(user, req, res, {
    mfaVerifiedAt: mfaVerified ? new Date() : null,
    deviceVerifiedAt,
    deviceHash,
    label,
    grace
  });
};

export const issueSessionResponse = async (
  user: any,
  req: Request,
  res: Response,
  opts: {
    mfaVerifiedAt?: Date | null;
    deviceVerifiedAt?: Date | null;
    deviceHash?: string | null;
    label?: string | null;
    grace?: Awaited<ReturnType<typeof ensureMfaGrace>>;
  }
) => {
  await clearFailedAuth(user.id);
  // Lane lives on Seller; attach for JWT when staff row lacks it.
  if (!user.dataLane && user.sellerId) {
    const seller = await prisma.seller.findUnique({
      where: { id: String(user.sellerId) },
      select: { dataLane: true }
    });
    user = { ...user, dataLane: seller?.dataLane || 'PUBLIC' };
  }
  const ua = String(req.get('user-agent') || '');
  const ip = clientIp(req) || '127.0.0.1';
  const created = await setOrgSessionCookie(res, user, {
    req,
    deviceIdHash: opts.deviceHash || null,
    deviceLabel: opts.label || null,
    ipAddress: ip,
    userAgent: ua,
    mfaVerifiedAt: opts.mfaVerifiedAt || null,
    deviceVerifiedAt: opts.deviceVerifiedAt || null,
    withCsrf: true
  });
  clearPlatformSessionCookie(res, req);

  if (opts.deviceHash && opts.deviceVerifiedAt) {
    await trustDevice({
      sellerStaffId: user.id,
      deviceIdHash: opts.deviceHash,
      label: opts.label || null,
      ipAddress: ip,
      userAgent: ua
    });
  }

  await auditSecurity(user.id, 'login.success', req, {
    device: opts.label || null,
    sessionRowId: created.sessionRowId,
    mfa: Boolean(opts.mfaVerifiedAt),
    deviceVerified: Boolean(opts.deviceVerifiedAt)
  });

  const grace = opts.grace || (await ensureMfaGrace(user.id));
  const wantsBearer = isSellerFlutterClient(req);
  const stores = await listStaffStores(String(user.id), user.sellerId ? String(user.sellerId) : null);
  const activeStore = stores.find((row) => row.active);
  const body: Record<string, unknown> = {
    status: 'ok',
    csrfToken: created.csrfSecret,
    mfaEnrollment: grace,
    user: {
      id: user.id,
      name: user.name,
      email: user.email,
      phoneNumber: user.phoneNumber || '',
      username: user.username || '',
      avatarUrl: user.avatarUrl || '',
      role: user.role,
      sellerId: user.sellerId,
      storeRole: activeStore?.storeRole || '',
      stores,
      mfaEnabled: Boolean(user.mfaEnabled),
      phoneVerified: Boolean(user.phoneVerified)
    },
    redirectTo: '/downloads'
  };
  // Browser panel uses HttpOnly cookie only. Flutter still needs a Bearer JWT.
  if (wantsBearer) {
    body.token = issueAuthToken(user, created.sessionId);
  }
  res.setHeader('Cache-Control', 'no-store');
  return res.json(body);
};

export const failAuthAttempt = async (sellerStaffId: string | null | undefined, req: Request) => {
  if (!sellerStaffId) {
    return resLikeGeneric();
  }
  const result = await recordFailedAuth(sellerStaffId);
  await auditSecurity(sellerStaffId, result.locked ? 'login.lockout' : 'login.fail', req, {
    locked: result.locked
  });
  if (result.locked) {
    return {
      status: 429,
      body: {
        error: ACCOUNT_LOCKED_ERROR,
        errorKey: 'err_account_locked',
        lockoutUntil: result.until?.toISOString()
      }
    };
  }
  return resLikeGeneric();
};

const resLikeGeneric = () => ({
  status: 401,
  body: { error: GENERIC_LOGIN_ERROR, errorKey: 'toast_login_invalid' }
});

export const MFA_ENROLLMENT_ALLOWLIST = new Set([
  '/api/auth/me',
  '/api/auth/logout',
  '/api/auth/csrf',
  '/api/auth/totp/setup',
  '/api/auth/totp/confirm',
  '/api/auth/passkey/register/options',
  '/api/auth/passkey/register/verify',
  '/api/auth/passkeys',
  '/api/auth/sessions',
  '/api/auth/revoke-other-sessions',
  '/api/auth/devices',
  '/api/auth/change-password',
  '/api/auth/update-account',
  '/api/auth/device/verify',
  '/api/auth/device/resend',
  '/api/auth/login-pass',
  '/api/auth/2fa/verify',
  '/api/auth/passkey/login/options',
  '/api/auth/passkey/login/verify'
]);

export const isMfaEnrollmentPath = (path: string) => {
  if (MFA_ENROLLMENT_ALLOWLIST.has(path)) return true;
  if (path.startsWith('/api/auth/passkeys/')) return true;
  if (path.startsWith('/api/auth/devices/')) return true;
  if (path === '/downloads' || path.startsWith('/downloads/') || path.startsWith('/download/')) return true;
  return false;
};
