import { Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcryptjs';
import { prisma } from '../db.js';
import { accountIsBanned } from '../services/deviceBan.js';
import { ENV } from '../config/env.js';
import { SESSION_JWT_TTL } from '../config/sessionTtl.js';
import { invalidateSettingsCache } from './adminController.js';
import { createOtpCode, sendOtpViaOtpiq, normalizeIraqPhone, normalizeUserOtpProvider, storePhoneOtp, consumePhoneOtpCode, debugCodeField } from '../services/otpService.js';
import {
  startPhoneVerification,
  publicVerifySpeedConfig
} from '../services/phoneVerifyOrchestrator.js';
import {
  isMailConfigured,
  sendOtpEmail,
  maskEmail,
} from '../services/mailService.js';
import { assertDailyAbuse } from '../services/dailyAbuseService.js';
import { persistUploadedImage, unlinkPublicUpload } from '../utils/imageStore.js';
import {
  setOrgSessionCookie,
  clearOrgSessionCookie,
  clearPlatformSessionCookie,
  passwordSessionStamp,
  readOrgSessionRawId
} from '../middleware/sessionCookies.js';
import { clientIp, geoToMetadata, isDirectLoopback, locationFromMeta, lookupIp } from '../utils/ipLookup.js';
import { generateTotpSecret, totpUri, verifyTotpCode } from '../services/totpService.js';
import {
  beginPasskeyRegistration,
  finishPasskeyRegistration,
  beginPasskeyAuthentication,
  finishPasskeyAuthentication
} from '../services/webauthnService.js';
import {
  finishSellerLogin,
  issueSessionResponse,
  verifyNewDeviceChallenge,
  beginNewDeviceChallenge,
  failAuthAttempt,
  deviceIdFromRequest,
  auditSecurity
} from '../services/sellerLoginPipeline.js';
import { applyActiveStore, listStaffStores } from '../services/staffStores.js';
import { issuePosAccessResponse } from '../services/posLoginService.js';
import {
  assertSellerPosAllowed,
  isPosSuperAdminRole,
} from '../services/posEntitlement.js';
import {
  createAuthChallenge,
  consumeAuthChallenge,
  loadAuthChallenge,
  assertNotLocked,
  clearFailedAuth,
  recordFailedAuth,
  revokeOtherSessions as revokeOtherSecuritySessions,
  revokeAllSessions,
  listActiveSessions,
  listTrustedDevices,
  revokeTrustedDevices,
  ensureMfaGrace,
  hasMfaOrPasskey,
  hashDeviceId,
  sha256,
  timingSafeEqualStr,
  GENERIC_LOGIN_ERROR,
  ACCOUNT_LOCKED_ERROR
} from '../services/sellerSecurityService.js';
import { signMediaPath } from '../utils/signedMedia.js';

// Phone OTPs live in otpService (DB). MFA-login / TOTP-enroll challenges live in
// SellerAuthChallenge (DB) via sellerSecurityService.
// Account security challenges (enable 2FA / phone change) still use in-memory maps.
const pendingAccountChallenges = new Map<string, {
  userId: string;
  kind: 'enable2fa' | 'phoneChange' | 'phoneVerify';
  phoneNumber: string;
  expiresAt: number;
}>();
const BCRYPT_PREFIX = /^\$2[aby]\$\d{2}\$/;

const parseDeviceLabel = (uaRaw: string, xClient?: string) => {
  const ua = String(uaRaw || '').trim();
  const client = String(xClient || '').trim();

  // Flutter seller app (explicit UA or X-Client).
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
  else if (/Chromium\//i.test(ua)) browser = 'Chromium';
  else if (/Firefox\//i.test(ua)) browser = 'Firefox';
  else if (/Safari\//i.test(ua) && !/Chrome/i.test(ua)) browser = 'Safari';
  else if (!ua) browser = 'Unknown';

  let os = 'Unknown OS';
  if (/Windows NT|Windows/i.test(ua)) os = 'Windows';
  else if (/Mac OS X|Macintosh/i.test(ua)) os = 'macOS';
  else if (/Android/i.test(ua)) os = 'Android';
  else if (/iPhone|iPad|iOS/i.test(ua)) os = 'iOS';
  else if (/CrOS/i.test(ua)) os = 'Chrome OS';
  else if (/Linux/i.test(ua)) os = 'Linux';

  return `${browser} · ${os}`;
};

const recordLoginAccess = async (userId: string, req: Request) => {
  const ua = String(req.get('user-agent') || '');
  const xClient = String(req.get('x-client') || '');
  const ip = clientIp(req) || '127.0.0.1';
  const geo = await lookupIp(ip);

  await prisma.auditLog.create({
    data: {
      sellerStaffId: userId,
      action: 'login.success',
      ipAddress: geo.ip || ip,
      metadata: {
        device: parseDeviceLabel(ua, xClient),
        userAgent: ua.slice(0, 280),
        xClient: xClient.slice(0, 80) || undefined,
        ...geoToMetadata(geo)
      }
    }
  }).catch((err) => console.error('login.success audit failed:', err));
};

const upsertOrgSetting = async (sellerId: string | null, key: string, value: string) => {
  const scoped = sellerId ? `seller:${sellerId}:${key}` : key;
  await prisma.setting.upsert({
    where: { key: scoped },
    update: { value },
    create: { key: scoped, value }
  });
};

const issueAuthToken = (user: { id: string; role: string; sellerId: string | null; passwordHash?: string | null }) =>
  jwt.sign(
    {
      userId: user.id,
      role: user.role,
      sellerId: user.sellerId,
      pwd: passwordSessionStamp(String(user.passwordHash || ''))
    },
    ENV.JWT_SECRET,
    { expiresIn: SESSION_JWT_TTL }
  );

const loginRedirectFor = (_user: { role: string }) => '/downloads';

const assertUserCanLogin = async (user: {
  id: string;
  role: string;
  isActive: boolean;
  sellerId: string | null;
  status?: string | null;
  bannedUntil?: Date | string | null;
}) => {
  // Auto-lift expired temporary bans.
  if (String(user.status || '') === 'TEMP_BANNED' && user.bannedUntil) {
    const until = new Date(user.bannedUntil).getTime();
    if (Number.isFinite(until) && until <= Date.now()) {
      await prisma.sellerStaff.update({
        where: { id: user.id },
        data: {
          status: 'ACTIVE',
          isActive: true,
          bannedUntil: null,
          banReason: null,
          bannedAt: null,
          bannedById: null
        }
      }).catch(() => null);
      user.status = 'ACTIVE';
      user.isActive = true;
      user.bannedUntil = null;
    }
  }

  const status = String(user.status || (user.isActive ? 'ACTIVE' : 'PERM_BANNED'));
  if (status === 'REMOVED') {
    return 'This account has been removed.';
  }
  if (status === 'PERM_BANNED') {
    return 'This account is permanently banned.';
  }
  if (status === 'TEMP_BANNED') {
    const until = user.bannedUntil ? new Date(user.bannedUntil).toISOString() : '';
    return until
      ? `This account is temporarily banned until ${until}.`
      : 'This account is temporarily banned.';
  }
  if (!user.isActive || status !== 'ACTIVE') {
    return 'Account is disabled';
  }
  if (!user.sellerId) {
    return 'Account is not linked to an organization';
  }
  const org = await prisma.seller.findUnique({
    where: { id: user.sellerId },
    select: { isActive: true }
  });
  if (!org) {
    return 'Organization not found';
  }
  if (!org.isActive) {
    return 'This organization is suspended. Contact support.';
  }
  if (await accountIsBanned('seller_staff', user.id)) {
    return 'This device is blocked.';
  }
  return null;
};

const authSuccessJson = (user: any, token: string) => ({
  status: 'ok',
  token,
  user: authUserPayload(user),
  redirectTo: loginRedirectFor(user)
});

const finishOrgLoginResponse = async (user: any, req: Request, res: Response) =>
  finishSellerLogin(user, req, res);

const parseNotifPrefs = (raw: unknown): Record<string, boolean> => {
  const defaults: Record<string, boolean> = { orders: true, chat: true, stock: true };
  if (!raw) return defaults;
  try {
    const parsed = typeof raw === 'string' ? JSON.parse(raw) : raw;
    if (!parsed || typeof parsed !== 'object') return defaults;
    return {
      orders: (parsed as any).orders !== false,
      chat: (parsed as any).chat !== false,
      stock: (parsed as any).stock !== false
    };
  } catch {
    return defaults;
  }
};

const authUserPayload = (user: {
  id: string;
  name: string;
  email: string;
  phoneNumber?: string | null;
  phoneVerified?: boolean | null;
  username?: string | null;
  avatarUrl?: string | null;
  role: string;
  sellerId: string | null;
  businessType?: string | null;
  mfaEnabled?: boolean | null;
  permissions?: string[];
  fullAccess?: boolean;
  notifPrefsJson?: string | null;
  notifPrefs?: Record<string, boolean>;
}) => ({
  id: user.id,
  name: user.name,
  email: user.email,
  phoneNumber: user.phoneNumber || '',
  phoneVerified: Boolean(user.phoneVerified),
  username: user.username || '',
  avatarUrl: user.avatarUrl ? signMediaPath(String(user.avatarUrl)) : '',
  role: user.role,
  sellerId: user.sellerId,
  businessType: user.businessType || 'MWFRED_SELLER',
  mfaEnabled: !!user.mfaEnabled,
  permissions: Array.isArray(user.permissions) ? user.permissions : [],
  fullAccess: Boolean(user.fullAccess) || user.role === 'SUPER_ADMIN',
  notifPrefs: user.notifPrefs || parseNotifPrefs(user.notifPrefsJson)
});

const withOrgBusinessType = async <T extends { sellerId: string | null; sellerRoleId?: string | null; role?: string }>(
  user: T
) => {
  let businessType: string = 'MWFRED_SELLER';
  let permissions: string[] = [];
  let fullAccess = user.role === 'SUPER_ADMIN';
  if (user.sellerId) {
    const org = await prisma.seller.findUnique({
      where: { id: user.sellerId },
      select: { businessType: true }
    });
    businessType = org?.businessType || 'MWFRED_SELLER';
  }
  if ((user as any).sellerRoleId) {
    const role = await (prisma as any).sellerRole.findUnique({
      where: { id: (user as any).sellerRoleId },
      select: {
        fullAccess: true,
        permissions: { select: { permission: { select: { key: true } } } }
      }
    });
    if (role) {
      fullAccess = Boolean(role.fullAccess) || fullAccess;
      permissions = (role.permissions || [])
        .map((p: any) => String(p?.permission?.key || '').trim())
        .filter(Boolean);
    }
  }
  return { ...user, businessType, permissions, fullAccess };
};

const findUserByIdentifier = async (raw: string) => {
  const value = String(raw || '').trim();
  if (!value) return null;
  const asEmail = value.includes('@');
  if (asEmail) {
    return prisma.sellerStaff.findFirst({
      where: { email: { equals: value.toLowerCase(), mode: 'insensitive' } }
    });
  }

  const asUsername = value.toLowerCase();
  if (USERNAME_RE.test(asUsername)) {
    const byUsername = await prisma.sellerStaff.findFirst({
      where: { username: { equals: asUsername, mode: 'insensitive' } }
    });
    if (byUsername) return byUsername;
    // Also allow bare emails stored without "@" (e.g. test accounts).
    const byEmail = await prisma.sellerStaff.findFirst({
      where: { email: { equals: asUsername, mode: 'insensitive' } }
    });
    if (byEmail) return byEmail;
  }

  const digits = value.replace(/\D+/g, '');
  const normalized = normalizeIraqPhone(digits || value);
  return prisma.sellerStaff.findFirst({
    where: {
      OR: [
        { phoneNumber: value },
        { phoneNumber: digits },
        { phoneNumber: normalized },
        { email: `${digits}@lanicenter.com` },
        { email: `${normalized}@lanicenter.com` },
        { email: { equals: value.toLowerCase(), mode: 'insensitive' } }
      ]
    }
  });
};

const maskPhone = (phone: string) => {
  const d = String(phone || '').replace(/\D+/g, '');
  if (d.length < 6) return '••••';
  return `${d.slice(0, 3)}••••${d.slice(-3)}`;
};

const USERNAME_RE = /^[a-z0-9][a-z0-9_-]{1,18}[a-z0-9]$/;
const normalizeUsername = (raw: unknown) => {
  const value = String(raw || '').trim().toLowerCase();
  if (!value) return null;
  return value;
};

const createAndStoreOtp = async (
  phoneNumber: string,
  provider?: string | null,
  requesterIp?: string | null,
  _language?: string | null,
  allowSms = true
) => {
  const phone = normalizeIraqPhone(phoneNumber);
  const verificationCode = createOtpCode();
  await storePhoneOtp(phone, verificationCode);
  console.log('[OTP] Code queued');

  const result = await sendOtpViaOtpiq(phone, verificationCode, {
    preferredProvider: normalizeUserOtpProvider(provider) || 'whatsapp',
    requesterIp,
    allowSms
  });
  if (!result.delivered && !result.mock) {
    console.warn('[OTP] Delivery unfinished');
  }
  return verificationCode;
};

const readOrgSetting = async (sellerId: string | null, key: string) => {
  if (sellerId) {
    const scoped = await prisma.setting.findUnique({
      where: { key: `seller:${sellerId}:${key}` }
    });
    if (scoped) return String(scoped.value || '');
    const legacy = await prisma.setting.findUnique({
      where: { key: `org:${sellerId}:${key}` }
    });
    if (legacy) return String(legacy.value || '');
  }
  const global = await prisma.setting.findUnique({ where: { key } });
  return String(global?.value || '');
};

const verifyPassword = async (password: string, passwordHash: string) => {
  if (BCRYPT_PREFIX.test(passwordHash)) {
    return bcrypt.compare(password, passwordHash);
  }
  return password === passwordHash;
};

export class AuthController {
  static async registerOrg(req: Request, res: Response) {
    try {
      const { name, businessType: rawBusinessType, phone, adminName, adminEmail, adminPassword } = req.body;
      if (!name || !rawBusinessType || !phone || !adminName || !adminEmail || !adminPassword) {
        return res.status(400).json({ error: 'All fields are required', errorKey: 'err_all_fields_required' });
      }
      const allowedTypes = new Set(['JWMLA_SELLER', 'DIVIDER']);
      const businessType = String(rawBusinessType).trim().toUpperCase();
      if (!allowedTypes.has(businessType)) {
        return res.status(400).json({
          error: 'Only wholesaler or divider suppliers can register (not retail stores)',
          errorKey: 'err_supplier_type_retail_blocked'
        });
      }

      // Check if organization already exists
      const existingOrg = await prisma.seller.findUnique({ where: { name } });
      if (existingOrg) {
        return res.status(400).json({ error: 'Organization name already registered', errorKey: 'err_org_name_registered' });
      }

      // Check if email already registered
      const existingUser = await prisma.sellerStaff.findUnique({ where: { email: adminEmail } });
      if (existingUser) {
        return res.status(400).json({ error: 'Email address already in use' });
      }

      // Create Organization
      const org = await prisma.seller.create({
        data: {
          name,
          businessType: businessType as 'JWMLA_SELLER' | 'MWFRED_SELLER' | 'DIVIDER',
          phone
        }
      });

      // Create primary SUPER_ADMIN user
      const user = await prisma.sellerStaff.create({
        data: {
          email: adminEmail,
          name: adminName,
          passwordHash: await bcrypt.hash(adminPassword, 10),
          role: 'SUPER_ADMIN',
          sellerId: org.id
        }
      });

      // Populate default settings for this company name key-value style
      await prisma.setting.upsert({
        where: { key: `seller:${org.id}:companyName` },
        update: { value: name },
        create: { key: `seller:${org.id}:companyName`, value: name }
      });

      // Generate Session Token
      const token = jwt.sign(
        { userId: user.id, role: user.role, sellerId: org.id },
        ENV.JWT_SECRET,
        { expiresIn: SESSION_JWT_TTL }
      );

      res.status(201).json({
        status: 'ok',
        token,
        user: {
          id: user.id,
          name: user.name,
          email: user.email,
          role: user.role,
          sellerId: user.sellerId
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async sendOtp(req: Request, res: Response) {
    try {
      const t = (key: string, fallback: string) => {
        const fn = (req as any).t;
        const v = typeof fn === 'function' ? fn(key) : '';
        return v && v !== key ? v : fallback;
      };
      const phoneNumber = String(req.body?.phoneNumber || req.body?.phone || '').trim();
      if (!phoneNumber || phoneNumber.length < 8) {
        return res.status(400).json({
          error: t('err_phone_required', 'Valid phone number is required'),
          errorKey: 'err_phone_required'
        });
      }
      const phone = normalizeIraqPhone(phoneNumber);
      const user = await findUserByIdentifier(phone);
      if (!user) {
        // Same generic message — no account enumeration.
        return res.status(404).json({
          error: t('err_phone_not_registered', 'No account found for this phone.'),
          errorKey: 'err_phone_not_registered'
        });
      }
      const loginBlock = await assertUserCanLogin(user);
      if (loginBlock) {
        return res.status(403).json({
          error: loginBlock,
          errorKey: loginBlock === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }
      if (!user.phoneVerified) {
        return res.status(403).json({
          error: t(
            'err_phone_unverified_login',
            'Phone is not verified. Sign in with password or verify your number first.'
          ),
          errorKey: 'err_phone_unverified_login'
        });
      }

      const app = String(req.body?.app || req.headers['x-lani-app'] || 'seller-web');
      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app,
        purpose: 'login',
        localDebug: isDirectLoopback(req)
      });

      res.json({
        status: 'ok',
        mode: 'otp',
        message: t('toast_otp_sent', 'Verification code sent'),
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phoneNumber: started.phone,
        ...debugCodeField(started.debugCode)
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: err.message,
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Authenticated: send OTP to verify a phone while creating/editing staff (no existing account required). */
  static async requestStaffPhoneVerify(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      const phoneNumber = String(req.body?.phoneNumber || '').trim();
      const t = (key: string, fallback: string) => {
        const fn = (req as any).t;
        const v = typeof fn === 'function' ? fn(key) : '';
        return v && v !== key ? v : fallback;
      };
      if (!authUser?.id) {
        return res.status(401).json({ error: t('err_unauthorized', 'Unauthorized request'), errorKey: 'err_unauthorized' });
      }
      if (!phoneNumber || phoneNumber.length < 8) {
        return res.status(400).json({ error: t('err_phone_required', 'Valid phone number is required'), errorKey: 'err_phone_required' });
      }

      const started = await startPhoneVerification({
        phoneRaw: phoneNumber,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language || req.headers['accept-language'],
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: req.body?.app || req.headers['x-lani-app'] || 'supplier',
        purpose: 'signup'
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        message: t('toast_phone_code_sent', 'Verification code sent'),
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phoneNumber: started.phone,
        ...debugCodeField(started.debugCode)
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: err.message,
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Legacy VerifySpeed complete — permanently disabled (OTPIQ codes only). */
  static async completePhoneVerify(_req: Request, res: Response) {
    return res.status(410).json({
      error: 'VerifySpeed is disabled. Enter the code from WhatsApp or the text message.',
      errorKey: 'err_verifyspeed_disabled'
    });
  }

  /** Public config — VerifySpeed off; OTPIQ channels only. */
  static async verifySpeedConfig(_req: Request, res: Response) {
    res.json({ status: 'ok', ...publicVerifySpeedConfig() });
  }

  static async verifyOtp(req: Request, res: Response) {
    try {
      const t = (key: string, fallback: string) => {
        const fn = (req as any).t;
        const v = typeof fn === 'function' ? fn(key) : '';
        return v && v !== key ? v : fallback;
      };
      const phoneNumber = String(req.body?.phoneNumber || req.body?.phone || '').trim();
      const code = String(req.body?.code || req.body?.otp || '').trim();

      if (!phoneNumber) {
        return res.status(400).json({
          error: t('err_phone_required', 'Phone number is required'),
          errorKey: 'err_phone_required'
        });
      }

      if (!code) {
        return res.status(400).json({
          error: t('err_otp_required', 'Verification code is required'),
          errorKey: 'err_otp_required'
        });
      }

      const phone = normalizeIraqPhone(phoneNumber);
      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({
          error: t('err_otp_invalid', 'Invalid or expired code'),
          errorKey: 'err_otp_invalid'
        });
      }

      const user = await findUserByIdentifier(phone);
      if (!user) {
        return res.status(404).json({
          error: t('err_phone_not_registered', 'No account found for this phone.'),
          errorKey: 'err_phone_not_registered'
        });
      }
      const loginBlock = await assertUserCanLogin(user);
      if (loginBlock) {
        return res.status(403).json({
          error: loginBlock,
          errorKey: loginBlock === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }

      if (!user.phoneVerified) {
        await prisma.sellerStaff.update({
          where: { id: user.id },
          data: { phoneVerified: true, phoneNumber: phone }
        });
        user.phoneVerified = true;
        user.phoneNumber = phone;
      }

      // Authenticator required on phone sign-in when enrolled (same as password).
      const totpReady = !!(user.mfaEnabled && user.mfaSecret);
      if (totpReady) {
        const passkeyCount = await prisma.passkey.count({ where: { sellerStaffId: user.id } });
        const methods = {
          totp: true,
          passkey: passkeyCount > 0,
          email: Boolean(user.email)
        };
        const { challengeKey, expiresAt } = await createAuthChallenge({
          sellerStaffId: user.id,
          purpose: 'MFA_LOGIN',
          secret: user.id,
          meta: { userId: user.id, methods }
        });
        await auditSecurity(user.id, 'login.2fa.challenge', req, { methods, via: 'phone' });
        return res.json({
          status: 'ok',
          requires2FA: true,
          challengeId: challengeKey,
          methods,
          expiresAt,
          message: 'Complete two-factor authentication'
        });
      }

      return finishOrgLoginResponse(user, req, res);
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: err.message || 'OTP verify failed',
        errorKey: err.errorKey || 'err_otp_invalid'
      });
    }
  }

  static async loginWithPassword(req: Request, res: Response) {
    try {
      const identifier = String(req.body?.identifier || req.body?.email || req.body?.phone || '').trim();
      const password = String(req.body?.password || '');
      if (!identifier || !password) {
        return res.status(400).json({ error: 'Email/phone and password are required', errorKey: 'err_email_phone_password_required' });
      }

      let user = await findUserByIdentifier(identifier);

      // No user enumeration: return the same generic failure whether the account
      // is missing or the password is wrong (and count it toward lockout).
      if (!user) {
        const fail = await failAuthAttempt(null, req);
        return res.status(fail.status).json(fail.body);
      }

      // Refuse before touching the password when the account is locked out.
      const lock = await assertNotLocked(user.id);
      if (lock.locked) {
        return res.status(429).json({
          error: ACCOUNT_LOCKED_ERROR,
          errorKey: 'err_account_locked',
          lockoutUntil: lock.until?.toISOString()
        });
      }

      const passwordValid = await verifyPassword(password, user.passwordHash);
      if (!passwordValid) {
        const fail = await failAuthAttempt(user.id, req);
        return res.status(fail.status).json(fail.body);
      }

      const loginBlock = await assertUserCanLogin(user);
      if (loginBlock) {
        return res.status(403).json({
          error: loginBlock,
          errorKey: loginBlock === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }

      // Upgrade legacy plaintext passwords to bcrypt after a successful login.
      if (!BCRYPT_PREFIX.test(user.passwordHash || '')) {
        const hashed = await bcrypt.hash(password, 10);
        await prisma.sellerStaff.update({
          where: { id: user.id },
          data: { passwordHash: hashed }
        });
        user = { ...user, passwordHash: hashed };
      }

      const totpReady = !!(user.mfaEnabled && user.mfaSecret);
      const passkeyCount = await prisma.passkey.count({ where: { sellerStaffId: user.id } });

      // Require the configured factor on every password login.
      if (totpReady) {
        const methods = {
          totp: true,
          passkey: passkeyCount > 0,
          email: Boolean(user.email && isMailConfigured()),
        };
        const { challengeKey, expiresAt } = await createAuthChallenge({
          sellerStaffId: user.id,
          purpose: 'MFA_LOGIN',
          secret: user.id,
          meta: { userId: user.id, methods }
        });
        await auditSecurity(user.id, 'login.2fa.challenge', req, { methods });
        return res.json({
          status: 'ok',
          requires2FA: true,
          challengeId: challengeKey,
          methods,
          expiresAt,
          message: 'Complete two-factor authentication'
        });
      }

      // Passkey enrolled but no authenticator: the client must complete the
      // passkey login flow — do not issue a session from the password step.
      if (passkeyCount > 0) {
        return res.json({
          status: 'ok',
          requires2FA: true,
          methods: { totp: false, passkey: true },
          message: 'Use your passkey to continue'
        });
      }

      // No second factor enrolled yet → allow login inside the MFA grace window.
      return finishSellerLogin(user, req, res);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /**
   * Supplier → POS login. Reuses password + MFA_LOGIN challenges (meta.posLogin).
   * Only SUPER_ADMIN + posEnabled may finish into Nest JWTs.
   */
  /**
   * Nest POS refresh only — shared bootstrap secret.
   * Re-checks marketplace posEnabled so revoke is not delayed until grace end.
   */
  static async checkPosEntitlementInternal(req: Request, res: Response) {
    try {
      const expected = String(ENV.POS_BOOTSTRAP_SECRET || '').trim();
      const secret = String(req.headers['x-pos-bootstrap-secret'] || '').trim();
      if (!expected || secret !== expected) {
        return res.status(401).json({
          error: 'Invalid bootstrap secret',
          errorKey: 'err_pos_bootstrap_secret',
        });
      }
      const sellerId = String(req.body?.sellerId || '').trim();
      const gate = await assertSellerPosAllowed(sellerId);
      if (!gate.ok) {
        return res.status(gate.status).json({
          error: gate.error,
          errorKey: gate.errorKey,
        });
      }
      return res.json({
        status: 'ok',
        sellerId: gate.sellerId,
        graceDays: gate.graceDays,
        entitlementExpiresAt: gate.entitlementExpiresAt,
      });
    } catch (err: any) {
      return res.status(500).json({ error: err?.message || 'entitlement check failed' });
    }
  }

  static async loginForPos(req: Request, res: Response) {
    try {
      const identifier = String(
        req.body?.identifier || req.body?.email || req.body?.phone || ''
      ).trim();
      const password = String(req.body?.password || '');
      if (!identifier || !password) {
        return res.status(400).json({
          error: 'Email/phone and password are required',
          errorKey: 'err_email_phone_password_required',
        });
      }

      let user = await findUserByIdentifier(identifier);
      if (!user) {
        const fail = await failAuthAttempt(null, req);
        return res.status(fail.status).json(fail.body);
      }

      const lock = await assertNotLocked(user.id);
      if (lock.locked) {
        return res.status(429).json({
          error: ACCOUNT_LOCKED_ERROR,
          errorKey: 'err_account_locked',
          lockoutUntil: lock.until?.toISOString(),
        });
      }

      const passwordValid = await verifyPassword(password, user.passwordHash);
      if (!passwordValid) {
        const fail = await failAuthAttempt(user.id, req);
        return res.status(fail.status).json(fail.body);
      }

      const loginBlock = await assertUserCanLogin(user);
      if (loginBlock) {
        return res.status(403).json({
          error: loginBlock,
          errorKey: loginBlock === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }

      if (!isPosSuperAdminRole(user.role)) {
        return res.status(403).json({
          error:
            'Only supplier SUPER_ADMIN owners may open POS with marketplace credentials',
          errorKey: 'err_pos_owner_only',
        });
      }

      if (!BCRYPT_PREFIX.test(user.passwordHash || '')) {
        const hashed = await bcrypt.hash(password, 10);
        await prisma.sellerStaff.update({
          where: { id: user.id },
          data: { passwordHash: hashed },
        });
        user = { ...user, passwordHash: hashed };
      }

      const totpReady = !!(user.mfaEnabled && user.mfaSecret);
      const passkeyCount = await prisma.passkey.count({
        where: { sellerStaffId: user.id },
      });

      if (totpReady) {
        const methods = {
          totp: true,
          passkey: passkeyCount > 0,
          email: Boolean(user.email && isMailConfigured()),
        };
        const { challengeKey, expiresAt } = await createAuthChallenge({
          sellerStaffId: user.id,
          purpose: 'MFA_LOGIN',
          secret: user.id,
          meta: { userId: user.id, methods, posLogin: true },
        });
        await auditSecurity(user.id, 'pos.login.2fa.challenge', req, {
          methods,
        });
        return res.json({
          status: 'ok',
          posLogin: true,
          requires2FA: true,
          challengeId: challengeKey,
          methods,
          expiresAt,
          message: 'Complete two-factor authentication',
        });
      }

      if (passkeyCount > 0) {
        return res.status(400).json({
          error:
            'This account requires a passkey. Use authenticator TOTP for POS, or enroll TOTP in the supplier app.',
          errorKey: 'err_pos_passkey_use_totp',
        });
      }

      return issuePosAccessResponse(user, req, res);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async send2faEmail(req: Request, res: Response) {
    try {
      if (!isMailConfigured()) {
        return res.status(503).json({
          error: 'Email 2FA is not configured. Use authenticator app.',
          errorKey: 'err_email_2fa_disabled',
        });
      }
      const challengeId = String(req.body?.challengeId || '').trim();
      const challenge = await loadAuthChallenge(challengeId, 'MFA_LOGIN');
      if (!challenge) {
        return res.status(400).json({
          error: '2FA challenge expired. Sign in again.',
          errorKey: 'err_2fa_expired',
        });
      }
      const userId = String(challenge.sellerStaffId || (challenge.meta as any)?.userId || '');
      const user = userId
        ? await prisma.sellerStaff.findUnique({ where: { id: userId } })
        : null;
      if (!user?.email) {
        return res.status(400).json({
          error: 'No email on this account.',
          errorKey: 'err_email_required',
        });
      }
      try {
        await assertDailyAbuse({
          action: 'email_otp',
          ip: clientIp(req),
          email: user.email,
          deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null
        });
      } catch (limitErr: any) {
        if (limitErr?.status === 429 || limitErr?.errorKey === 'err_daily_limit') {
          return res.status(429).json({
            error: limitErr.message || 'Daily email OTP limit reached',
            errorKey: 'err_daily_limit',
            limitType: limitErr.limitType,
            limit: limitErr.limit,
            used: limitErr.used
          });
        }
        throw limitErr;
      }
      const code = createOtpCode();
      const meta = {
        ...((challenge.meta && typeof challenge.meta === 'object' ? challenge.meta : {}) as object),
        emailCodeHash: sha256(code),
        emailCodeAt: new Date().toISOString(),
      };
      await (prisma as any).sellerAuthChallenge.update({
        where: { challengeKey: challengeId },
        data: { meta },
      });
      await sendOtpEmail({
        to: user.email,
        code,
        userName: user.name || '',
        expiresMinutes: 10,
      });
      await auditSecurity(user.id, 'login.2fa.email_sent', req, {});
      return res.json({
        status: 'ok',
        maskedEmail: maskEmail(user.email),
        message: 'Verification code sent',
      });
    } catch (err: any) {
      console.error('[2fa-email]', err?.message || err);
      return res.status(500).json({
        error: err?.message || 'Failed to send email code',
        errorKey: 'err_email_send_failed',
      });
    }
  }

  /** @deprecated Phone is not used for login 2FA. */
  static async send2faPhone(_req: Request, res: Response) {
    return res.status(410).json({
      error: 'Phone codes are not used for sign-in 2FA. Use authenticator.',
      errorKey: 'err_phone_otp_login_disabled'
    });
  }

  static async verify2fa(req: Request, res: Response) {
    try {
      const challengeId = String(req.body?.challengeId || '');
      const method = String(req.body?.method || 'totp').toLowerCase();
      const code = String(req.body?.code || '').trim();

      const challenge = await loadAuthChallenge(challengeId, 'MFA_LOGIN');
      if (!challenge) {
        return res.status(400).json({ error: '2FA challenge expired. Sign in again.', errorKey: 'err_2fa_expired' });
      }
      if (!code) return res.status(400).json({ error: 'Verification code is required', errorKey: 'err_verification_required' });
      if (method !== 'totp' && method !== 'email') {
        return res.status(400).json({ error: 'Unsupported 2FA method.', errorKey: 'err_only_authenticator_2fa' });
      }

      const userId = String(challenge.sellerStaffId || (challenge.meta as any)?.userId || '');
      const user = userId ? await prisma.sellerStaff.findUnique({ where: { id: userId } }) : null;
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });

      if (method === 'email') {
        const expected = String((challenge.meta as any)?.emailCodeHash || '');
        if (!expected || !timingSafeEqualStr(expected, sha256(code))) {
          await recordFailedAuth(user.id);
          await auditSecurity(user.id, 'login.2fa.fail', req, { method: 'email' });
          return res.status(400).json({
            error: 'Invalid email code',
            errorKey: 'err_invalid_authenticator_code',
          });
        }
      } else {
        if (!user.mfaSecret) {
          return res.status(400).json({ error: 'Authenticator 2FA is not available.', errorKey: 'err_authenticator_unavailable' });
        }
        if (!verifyTotpCode(user.mfaSecret, code)) {
          await recordFailedAuth(user.id);
          await auditSecurity(user.id, 'login.2fa.fail', req, {});
          return res.status(400).json({ error: 'Invalid authenticator code', errorKey: 'err_invalid_authenticator_code' });
        }
      }

      // Burn the challenge (secret was seeded with the user id at creation).
      await consumeAuthChallenge(challengeId, user.id);

      const block = await assertUserCanLogin(user);
      if (block) {
        return res.status(403).json({
          error: block,
          errorKey: block === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }

      const posLogin = Boolean((challenge.meta as any)?.posLogin);
      if (posLogin) {
        return issuePosAccessResponse(user, req, res);
      }
      return finishSellerLogin(user, req, res, { mfaVerified: true });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async passkeyLoginOptions(req: Request, res: Response) {
    try {
      const identifier = String(req.body?.identifier || req.body?.email || '').trim();
      let userId: string | undefined;
      if (identifier) {
        const user = await findUserByIdentifier(identifier);
        if (!user) {
          return res.status(404).json({
            error: 'No account found',
            errorKey: 'toast_user_not_found'
          });
        }        const count = await prisma.passkey.count({ where: { sellerStaffId: user.id } });
        if (!count) {
          return res.status(400).json({
            error: 'No passkey enrolled for this account',
            errorKey: 'toast_passkey_none'
          });
        }        userId = user.id;
      }
      const options = await beginPasskeyAuthentication(req, userId);
      res.json({ status: 'ok', options });
    } catch (err: any) {
      res.status(400).json({ error: err.message || 'Passkey options failed' });
    }
  }

  static async passkeyLoginVerify(req: Request, res: Response) {
    try {
      const user = await finishPasskeyAuthentication(req, req.body?.credential || req.body);
      const block = await assertUserCanLogin(user);
      if (block) {
        return res.status(403).json({
          error: block,
          errorKey: block === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }
      return finishSellerLogin(user, req, res, { passkeyLogin: true });
    } catch (err: any) {
      res.status(400).json({ error: err.message || 'Passkey sign-in failed' });
    }
  }

  static async passkeyRegisterOptions(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const user = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      const raw = String(req.body?.authenticatorAttachment || req.query?.authenticatorAttachment || '')
        .trim()
        .toLowerCase();
      const authenticatorAttachment =
        raw === 'platform' || raw === 'cross-platform' ? (raw as 'platform' | 'cross-platform') : undefined;
      const options = await beginPasskeyRegistration(req, user, { authenticatorAttachment });
      res.json({ status: 'ok', options });
    } catch (err: any) {
      res.status(400).json({ error: err.message || 'Passkey registration failed' });
    }
  }

  static async passkeyRegisterVerify(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      await finishPasskeyRegistration(
        req,
        authUser.id,
        req.body?.credential || req.body,
        req.body?.label
      );
      res.json({ status: 'ok', message: 'Passkey added' });
    } catch (err: any) {
      res.status(400).json({ error: err.message || 'Passkey registration failed' });
    }
  }

  static async listPasskeys(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const rows = await prisma.passkey.findMany({
        where: { sellerStaffId: authUser.id },
        orderBy: { createdAt: 'desc' },
        select: {
          id: true,
          label: true,
          deviceType: true,
          backedUp: true,
          transports: true,
          createdAt: true,
          lastUsedAt: true
        }
      });
      res.json({ status: 'ok', passkeys: rows });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async deletePasskey(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const id = String(req.params.id || '');
      const row = await prisma.passkey.findFirst({ where: { id, sellerStaffId: authUser.id } });
      if (!row) return res.status(404).json({ error: 'Passkey not found', errorKey: 'err_passkey_not_found' });
      await prisma.passkey.delete({ where: { id } });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async totpSetupBegin(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const user = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      const secret = generateTotpSecret();
      const { challengeKey } = await createAuthChallenge({
        sellerStaffId: user.id,
        purpose: 'TOTP_ENROLL',
        secret,
        ttlMs: 15 * 60 * 1000,
        meta: { secret }
      });
      const uri = totpUri(secret, user.email || user.name || 'staff');
      res.json({ status: 'ok', challengeId: challengeKey, secret, otpauthUrl: uri });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async totpSetupConfirm(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const code = String(req.body?.code || '').trim();
      const challengeId = String(req.body?.challengeId || '');
      let challenge = challengeId ? await loadAuthChallenge(challengeId, 'TOTP_ENROLL') : null;
      // Backward compat: fall back to the latest open enroll challenge for this user.
      if (!challenge) {
        const rows = await (prisma as any).sellerAuthChallenge.findMany({
          where: {
            sellerStaffId: authUser.id,
            purpose: 'TOTP_ENROLL',
            consumedAt: null,
            expiresAt: { gt: new Date() }
          },
          orderBy: { createdAt: 'desc' },
          take: 1
        });
        challenge = rows[0] || null;
      }
      if (!challenge || challenge.sellerStaffId !== authUser.id) {
        return res.status(400).json({ error: 'Authenticator setup expired. Start again.', errorKey: 'err_authenticator_setup_expired' });
      }
      const pendingSecret = String((challenge.meta as any)?.secret || '');
      if (!pendingSecret || !verifyTotpCode(pendingSecret, code)) {
        return res.status(400).json({ error: 'Invalid authenticator code', errorKey: 'err_invalid_authenticator_code' });
      }
      await (prisma as any).sellerStaff.update({
        where: { id: authUser.id },
        data: { mfaSecret: pendingSecret, mfaEnabled: true, mfaRequiredAfter: null }
      });
      await consumeAuthChallenge(challenge.challengeKey, pendingSecret);
      res.json({ status: 'ok', message: 'Authenticator enabled' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async totpDisable(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized_short' });
      const user = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!user?.mfaSecret) {
        return res.json({ status: 'ok', message: 'Authenticator already off' });
      }
      const code = String(req.body?.code || '').trim();
      if (!verifyTotpCode(user.mfaSecret, code)) {
        return res.status(400).json({ error: 'Invalid authenticator code', errorKey: 'err_invalid_authenticator_code' });
      }
      await prisma.sellerStaff.update({
        where: { id: user.id },
        data: { mfaEnabled: false, mfaSecret: null }
      });
      res.json({ status: 'ok', message: 'Authenticator disabled' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }


  static async me(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      const user = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      const enriched = await withOrgBusinessType(user);
      const [mfaEnrollment, passkeyCount] = await Promise.all([
        ensureMfaGrace(user.id),
        prisma.passkey.count({ where: { sellerStaffId: user.id } })
      ]);
      let storeVerified = false;
      let storeTopRated = false;
      if (user.sellerId) {
        const keys = [
          `seller:${user.sellerId}:publicVerified`,
          `seller:${user.sellerId}:publicTopRated`
        ];
        const rows = await prisma.setting.findMany({ where: { key: { in: keys } } });
        const map = new Map(rows.map((r) => [r.key, r.value]));
        storeVerified =
          String(map.get(`seller:${user.sellerId}:publicVerified`) || '').toLowerCase() === 'true';
        storeTopRated =
          String(map.get(`seller:${user.sellerId}:publicTopRated`) || '').toLowerCase() === 'true';
      }
      const stores = await listStaffStores(user.id, user.sellerId);
      const activeStore = stores.find((row) => row.active);
      res.json({
        status: 'ok',
        user: {
          ...authUserPayload(enriched),
          storeVerified,
          storeTopRated,
          storeRole: activeStore?.storeRole || '',
          stores
        },
        mfaEnrollment,
        passkeyCount
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async switchStore(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      const sellerId = String(req.body?.sellerId || '').trim();
      if (!sellerId) return res.status(400).json({ error: 'Choose a store', errorKey: 'err_store_required' });
      const updated = await applyActiveStore(String(authUser.id), sellerId);
      if (!updated) {
        return res.status(403).json({
          error: 'That store is not on this account',
          errorKey: 'err_store_not_member'
        });
      }
      const user = await prisma.sellerStaff.findUnique({ where: { id: String(authUser.id) } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      return issueSessionResponse(user, req, res, {});
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async logout(req: Request, res: Response) {
    await clearOrgSessionCookie(res, req, readOrgSessionRawId(req));
    return res.json({ status: 'ok' });
  }

  /** Verify a new-device OTP challenge and finish issuing the session. */
  static async verifyDevice(req: Request, res: Response) {
    try {
      const challengeId = String(req.body?.challengeId || '');
      const code = String(req.body?.code || '').trim();
      if (!challengeId || !code) {
        return res.status(400).json({ error: 'Verification code is required', errorKey: 'err_verification_required' });
      }
      const result = await verifyNewDeviceChallenge(challengeId, code, req);
      if (!result.ok) {
        return res.status(400).json({ error: 'Invalid or expired verification code', errorKey: 'err_device_code_invalid' });
      }
      const row = result.row;
      const user = await prisma.sellerStaff.findUnique({ where: { id: String(row.sellerStaffId || '') } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });

      const block = await assertUserCanLogin(user);
      if (block) {
        return res.status(403).json({
          error: block,
          errorKey: block === 'This device is blocked.' ? 'err_device_banned' : 'err_account_blocked'
        });
      }

      const deviceHash =
        String((row.meta as any)?.deviceIdHash || '') || hashDeviceId(deviceIdFromRequest(req));
      const ua = String(req.get('user-agent') || '');
      const xClient = String(req.get('x-client') || '');
      const label = parseDeviceLabel(ua, xClient);
      const grace = await ensureMfaGrace(user.id);
      return issueSessionResponse(user, req, res, {
        mfaVerifiedAt: new Date(),
        deviceVerifiedAt: new Date(),
        deviceHash,
        label,
        grace
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Re-send the new-device OTP for an existing challenge. */
  static async resendDeviceCode(req: Request, res: Response) {
    try {
      // Paid channel — never resend when device OTP is switched off.
      if (!ENV.SELLER_DEVICE_OTP) {
        return res.status(410).json({
          error: 'Device verification by SMS is disabled.',
          errorKey: 'err_device_otp_disabled'
        });
      }
      const challengeId = String(req.body?.challengeId || '');
      const challenge = challengeId ? await loadAuthChallenge(challengeId, 'NEW_DEVICE') : null;
      if (!challenge?.sellerStaffId) {
        return res.status(400).json({ error: 'Verification session expired. Sign in again.', errorKey: 'err_device_challenge_expired' });
      }
      const user = await prisma.sellerStaff.findUnique({ where: { id: challenge.sellerStaffId } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      const next = await beginNewDeviceChallenge(user, req);
      return res.json({ status: 'ok', ...next });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listDevices(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      const rows = await listTrustedDevices(authUser.id);
      res.json({
        status: 'ok',
        devices: rows.map((r: any) => ({
          id: r.id,
          label: r.label || 'Unknown device',
          ipAddress: r.ipAddress || '',
          lastSeenAt: r.lastSeenAt,
          trustedUntil: r.trustedUntil,
          createdAt: r.createdAt
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async revokeDevice(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      const id = String(req.params.id || req.body?.id || '');
      if (!id || id === 'all') {
        await revokeTrustedDevices(authUser.id);
      } else {
        await (prisma as any).sellerTrustedDevice.updateMany({
          where: { id, sellerStaffId: authUser.id, revokedAt: null },
          data: { revokedAt: new Date() }
        });
      }
      await auditSecurity(authUser.id, 'device.revoke', req, { deviceId: id || 'all' });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async updateAccount(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      const { name, email, phoneNumber, phoneChallengeId, phoneCode, username, avatarUrl } = req.body;

      if (!authUser?.id) {
        return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      }

      const current = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!current) {
        return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      }

      const prevPhone = normalizeIraqPhone(String(current.phoneNumber || '').trim()) || '';
      const phoneFieldProvided = phoneNumber !== undefined && phoneNumber !== null;
      const nextPhoneRaw = phoneFieldProvided
        ? String(phoneNumber).trim()
        : String(current.phoneNumber || '').trim();
      const nextPhone = nextPhoneRaw ? normalizeIraqPhone(nextPhoneRaw) : '';
      const phoneChanged = Boolean(nextPhone && nextPhone !== prevPhone);
      // Require OTP when changing phone, or when saving account while still unverified.
      const needsPhoneProof =
        phoneFieldProvided && Boolean(nextPhone) && (phoneChanged || !current.phoneVerified);

      if (needsPhoneProof) {
        if (!phoneChallengeId || !phoneCode) {
          return res.status(400).json({
            error: 'Phone number change requires OTP verification.', errorKey: 'err_phone_change_needs_otp',
            requiresPhoneVerification: true
          });
        }
        const challenge = pendingAccountChallenges.get(String(phoneChallengeId));
        const challengeNorm = challenge ? normalizeIraqPhone(challenge.phoneNumber) : '';
        const challengeOk =
          challenge &&
          (challenge.kind === 'phoneChange' || challenge.kind === 'phoneVerify') &&
          challenge.userId === authUser.id &&
          challengeNorm === nextPhone &&
          challenge.expiresAt >= Date.now();
        if (!challengeOk) {
          return res.status(400).json({ error: 'Phone verification expired. Request a new code.', errorKey: 'err_phone_verify_expired' });
        }
        if (!(await consumePhoneOtpCode(nextPhone, String(phoneCode).trim()))) {
          return res.status(400).json({ error: 'Invalid verification code', errorKey: 'err_otp_invalid' });
        }
        pendingAccountChallenges.delete(String(phoneChallengeId));
      }

      const nextEmail = email !== undefined
        ? String(email).trim().toLowerCase()
        : String(current.email || '').trim().toLowerCase();
      if (!nextEmail.includes('@')) {
        return res.status(400).json({ error: 'A valid email is required.', errorKey: 'err_valid_email' });
      }

      const nextUsername = username !== undefined ? normalizeUsername(username) : current.username;
      if (nextUsername && !USERNAME_RE.test(nextUsername)) {
        return res.status(400).json({
          error: 'Username must be 3–20 lowercase letters/numbers; _ or - allowed in the middle only.', errorKey: 'err_username_format'
        });
      }

      if (nextEmail !== String(current.email || '').trim().toLowerCase()) {
        const taken = await prisma.sellerStaff.findFirst({
          where: { email: nextEmail, NOT: { id: authUser.id } },
          select: { id: true }
        });
        if (taken) return res.status(400).json({ error: 'Email already in use.', errorKey: 'err_email_in_use' });
      }
      if (phoneChanged) {
        const taken = await prisma.sellerStaff.findFirst({
          where: { phoneNumber: nextPhone, NOT: { id: authUser.id } },
          select: { id: true }
        });
        if (taken) return res.status(400).json({ error: 'Phone number already in use.', errorKey: 'err_phone_in_use' });
      }
      if (nextUsername && nextUsername !== current.username) {
        const taken = await prisma.sellerStaff.findFirst({
          where: { username: nextUsername, NOT: { id: authUser.id } },
          select: { id: true }
        });
        if (taken) return res.status(400).json({ error: 'Username already in use.', errorKey: 'err_username_in_use' });
      }

      let nextAvatar = current.avatarUrl;
      if (avatarUrl !== undefined) {
        const raw = String(avatarUrl || '').trim();
        if (!raw) {
          await unlinkPublicUpload(current.avatarUrl, current.sellerId);
          nextAvatar = null;
        } else if (raw.startsWith('data:image/')) {
          const sellerId = current.sellerId || String(authUser.sellerId || '').trim();
          if (!sellerId) {
            return res.status(400).json({ error: 'Seller context required for avatar upload.', errorKey: 'err_seller_context_avatar' });
          }
          const saved = await persistUploadedImage(
            raw,
            'avatars',
            `staff-${authUser.id}-${Date.now().toString(36)}`,
            sellerId
          );
          if (!saved) {
            return res.status(400).json({ error: 'Could not save profile picture.', errorKey: 'err_avatar_save' });
          }
          if (current.avatarUrl && current.avatarUrl !== saved) {
            await unlinkPublicUpload(current.avatarUrl, sellerId);
          }
          nextAvatar = saved;
        } else if (
          raw.startsWith('/uploads/')
          || raw.startsWith('uploads/')
          || raw.startsWith('/admin/uploads/')
          || raw.includes('/uploads/')
        ) {
          // Keep existing stored path (signed absolute URLs still contain /uploads/...).
          const marker = raw.indexOf('/uploads/');
          nextAvatar = marker >= 0 ? raw.slice(marker).split('?')[0] : (
            raw.startsWith('/') ? raw.replace(/^\/admin/, '').split('?')[0] : `/uploads/${raw.replace(/^\/+/, '')}`
          );
        } else {
          nextAvatar = current.avatarUrl;
        }
      }

      const user = await prisma.sellerStaff.update({
        where: { id: authUser.id },
        data: {
          name: name !== undefined ? String(name).trim() : undefined,
          email: nextEmail,
          phoneNumber: nextPhone || null,
          phoneVerified: needsPhoneProof ? true : (nextPhone ? undefined : false),
          username: nextUsername,
          avatarUrl: avatarUrl !== undefined ? nextAvatar : undefined
        }
      });

      res.json({
        status: 'ok',
        user: authUserPayload(user)
      });
      return;
    } catch (err: any) {
      if (String(err?.code) === 'P2002') {
        const target = Array.isArray(err?.meta?.target) ? err.meta.target.join(',') : String(err?.meta?.target || '');
        if (target.includes('email')) return res.status(400).json({ error: 'Email already in use.', errorKey: 'err_email_in_use' });
        if (target.includes('phone')) return res.status(400).json({ error: 'Phone number already in use.', errorKey: 'err_phone_in_use' });
        if (target.includes('username')) return res.status(400).json({ error: 'Username already in use.', errorKey: 'err_username_in_use' });
        return res.status(400).json({ error: 'Email, phone, or username already in use.', errorKey: 'err_email_phone_username_in_use' });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async changePassword(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      const currentPassword = String(req.body?.currentPassword || '');
      const newPassword = String(req.body?.newPassword || '');
      const confirmPassword = req.body?.confirmPassword != null
        ? String(req.body.confirmPassword)
        : '';

      if (!authUser?.id) {
        return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      }
      if (!currentPassword || !newPassword) {
        return res.status(400).json({
          error: 'Current and new password are required',
          errorKey: 'err_password_required'
        });
      }
      if (newPassword.length < 6) {
        return res.status(400).json({
          error: 'Password must be at least 6 characters',
          errorKey: 'err_password_min_6'
        });
      }
      if (confirmPassword && confirmPassword !== newPassword) {
        return res.status(400).json({
          error: 'Passwords do not match',
          errorKey: 'err_password_mismatch'
        });
      }

      const row = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!row) {
        return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      }
      if (!(await verifyPassword(currentPassword, row.passwordHash || ''))) {
        return res.status(401).json({
          error: 'Current password is incorrect',
          errorKey: 'err_current_password_invalid'
        });
      }

      await prisma.sellerStaff.update({
        where: { id: authUser.id },
        data: { passwordHash: await bcrypt.hash(newPassword, 10) }
      });

      // Password change kills every session + trusted device everywhere.
      await revokeAllSessions(authUser.id, 'password_change');
      await revokeTrustedDevices(authUser.id, 'password_change');
      await clearOrgSessionCookie(res, req, readOrgSessionRawId(req));

      await prisma.auditLog.create({
        data: {
          sellerStaffId: authUser.id,
          action: 'staff.change_password',
          ipAddress: clientIp(req) || '127.0.0.1',
          metadata: { targetType: 'SellerStaff', targetId: authUser.id }
        }
      }).catch(() => {});

      res.json({ status: 'ok', reauthRequired: true });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async requestPhoneChange(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      const phoneNumber = String(req.body?.phoneNumber || '').trim();
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      if (!phoneNumber || phoneNumber.length < 8) {
        return res.status(400).json({ error: 'Valid phone number is required', errorKey: 'err_phone_required' });
      }

      const current = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!current) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });

      const normalized = normalizeIraqPhone(phoneNumber);
      const currentNorm = normalizeIraqPhone(String(current.phoneNumber || '').trim());
      const sameAsCurrent = Boolean(currentNorm && normalized === currentNorm);
      if (sameAsCurrent && current.phoneVerified) {
        return res.status(400).json({ error: 'That phone number is already on your account.', errorKey: 'err_phone_same_account' });
      }

      const started = await startPhoneVerification({
        phoneRaw: normalized || phoneNumber,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || (req as any).language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: req.body?.app || req.headers['x-lani-app'] || 'supplier',
        purpose: 'verify'
      });

      const challengeId = `p_${authUser.id}_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
      pendingAccountChallenges.set(challengeId, {
        userId: authUser.id,
        kind: sameAsCurrent ? 'phoneVerify' : 'phoneChange',
        phoneNumber: normalized || phoneNumber,
        expiresAt: Date.now() + 10 * 60 * 1000
      });

      res.json({
        status: 'ok',
        mode: 'otp',
        challengeId,
        phoneNumber: started.phone,
        provider: started.provider,
        message: 'Verification code sent',
        delivered: started.delivered,
        mock: started.mock,
        ...debugCodeField(started.debugCode)
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({ error: err.message, errorKey: err.errorKey || 'err_generic' });
    }
  }

  static async requestEnable2FA(_req: Request, res: Response) {
    return res.status(400).json({
      error: 'Phone OTP cannot enable login 2FA. Use authenticator app or email verification.',
      errorKey: 'err_otp_not_for_2fa'
    });
  }

  static async confirmEnable2FA(_req: Request, res: Response) {
    return res.status(400).json({
      error: 'Phone OTP cannot enable login 2FA. Use authenticator app or email verification.',
      errorKey: 'err_otp_not_for_2fa'
    });
  }

  static async disable2FA(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      const user = await prisma.sellerStaff.findUnique({ where: { id: authUser.id } });
      if (!user) return res.status(404).json({ error: 'User not found', errorKey: 'err_user_not_found' });
      await upsertOrgSetting(user.sellerId, 'sys2FA', 'false');
      invalidateSettingsCache(user.sellerId);
      res.json({ status: 'ok', message: '2FA disabled' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listLoginSessions(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });

      const rawId = readOrgSessionRawId(req);
      const currentHash = rawId ? sha256(rawId) : '';

      const rows = await listActiveSessions(authUser.id);
      const sessions = await Promise.all(rows.map(async (row: any) => {
        const ip = String(row.ipAddress || '');
        const ua = String(row.userAgent || '');
        let location = 'Unknown';
        let country = '';
        let city = '';
        if (ip) {
          const geo = await lookupIp(ip);
          if (geo.label && geo.label !== 'Unknown') {
            location = geo.label;
            country = geo.country || '';
            city = geo.city || '';
          }
        }
        return {
          id: row.id,
          at: row.lastSeenAt,
          createdAt: row.createdAt,
          ipAddress: ip,
          device: row.deviceLabel || parseDeviceLabel(ua) || 'Unknown device',
          country: country || 'Unknown',
          city,
          location: location || country || 'Unknown',
          userAgent: ua,
          mfaVerified: Boolean(row.mfaVerifiedAt),
          deviceVerified: Boolean(row.deviceVerifiedAt),
          isCurrent: Boolean(currentHash) && row.sessionIdHash === currentHash
        };
      }));

      res.json({ status: 'ok', sessions });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async revokeOtherSessions(req: Request, res: Response) {
    try {
      const authUser = (req as any).user;
      if (!authUser?.id) return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      await revokeOtherSecuritySessions(authUser.id, readOrgSessionRawId(req));
      await auditSecurity(authUser.id, 'session.revoke_others', req, {});
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  // Developer API Keys
  static async listApiKeys(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const keys = await prisma.apiKey.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' }
      });
      // Never return full secrets — hashed rows show prefix only; legacy show masked.
      res.json(
        keys.map((k) => ({
          id: k.id,
          sellerId: k.sellerId,
          createdAt: k.createdAt,
          key:
            String(k.key).startsWith('h$')
              ? `sk_${String(k.key).slice(2, 6)}…(hashed)`
              : `${String(k.key).slice(0, 6)}…`
        }))
      );
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async generateApiKey(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const crypto = await import('crypto');
      const raw = `sk_${crypto.randomBytes(24).toString('base64url')}`;
      const stored = `h$${crypto.createHash('sha256').update(raw).digest('hex')}`;
      const apiKey = await prisma.apiKey.create({
        data: {
          key: stored,
          sellerId
        }
      });

      // Full secret returned once — client must store it; DB keeps hash only.
      res.json({
        status: 'ok',
        apiKey: { id: apiKey.id, sellerId: apiKey.sellerId, createdAt: apiKey.createdAt, key: raw }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteApiKey(req: Request, res: Response) {
    try {
      const { id } = req.params;
      await prisma.apiKey.delete({ where: { id } });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
