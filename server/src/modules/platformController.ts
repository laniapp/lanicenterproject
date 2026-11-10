import { Request, Response, NextFunction } from 'express';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import { SESSION_JWT_TTL } from '../config/sessionTtl.js';
import {
  setPlatformSessionCookie,
  clearPlatformSessionCookie,
  readPlatformSession,
  clearOrgSessionCookie
} from '../middleware/sessionCookies.js';
import { normalizeIraqPhone, consumePhoneOtpCode, debugCodeField } from '../services/otpService.js';
import { publicIdsFor, sellerIdsForQuery } from '../services/peopleDesk.js';
import {
  startPhoneVerification,
} from '../services/phoneVerifyOrchestrator.js';
import {
  OPS_DENIED,
  OPS_REACTIVATE_PENDING,
  bothOwnersApproved,
  isOpsOwnerEmail,
  opsSessionAllowed,
  parseReactivatePending,
  reactivateSettingKey,
  recordReactivateApproval,
} from './opsPrincipals.js';
import { requestDataLane, sellerLaneWhere } from '../services/dataLane.js';
import { applyActiveStore, ensureStaffStore, parseStoreRole, rankForStoreRole } from '../services/staffStores.js';

const BCRYPT_PREFIX = /^\$2[aby]\$\d{2}\$/;
const PLATFORM_JWT_TYP = 'platform';

const verifyPassword = async (plain: string, hash: string | null | undefined) => {
  if (!hash) return false;
  if (BCRYPT_PREFIX.test(hash)) return bcrypt.compare(plain, hash);
  return plain === hash;
};

const issuePlatformToken = (user: { id: string; role: string; dataLane?: string | null }) =>
  jwt.sign(
    {
      platformOperatorId: user.id,
      role: user.role,
      typ: PLATFORM_JWT_TYP,
      dataLane: String(user.dataLane || 'PUBLIC').toUpperCase() === 'TEST' ? 'TEST' : 'PUBLIC'
    },
    ENV.JWT_SECRET,
    { expiresIn: SESSION_JWT_TTL }
  );

const publicOperator = (user: {
  id: string;
  email: string;
  name: string;
  phone: string | null;
  role: string;
  isActive: boolean;
  createdAt?: Date;
  permissions?: unknown;
  mfaEnabled?: boolean;
}) => ({
  id: user.id,
  email: user.email,
  name: user.name,
  phone: user.phone,
  role: user.role,
  isActive: user.isActive,
  permissions: Array.isArray(user.permissions) ? user.permissions : [],
  mfaEnabled: !!user.mfaEnabled,
  ...(user.createdAt ? { createdAt: user.createdAt } : {})
});

const loadSellerFlags = async (sellerId: string) => {
  const keys = [
    `seller:${sellerId}:publicVerified`,
    `seller:${sellerId}:publicTopRated`,
    `seller:${sellerId}:posEnabled`,
  ];
  const rows = await prisma.setting.findMany({ where: { key: { in: keys } } });
  const map = new Map(rows.map((r) => [r.key, r.value]));
  const truthy = (k: string) =>
    String(map.get(k) || '')
      .trim()
      .toLowerCase() === 'true';
  return {
    verified: truthy(`seller:${sellerId}:publicVerified`),
    topRated: truthy(`seller:${sellerId}:publicTopRated`),
    posEnabled: truthy(`seller:${sellerId}:posEnabled`),
  };
};

const requireOwner = (req: Request, res: Response): boolean => {
  const actor = (req as any).PlatformOperator;
  if (!opsSessionAllowed(actor)) {
    res.status(403).json({ ...OPS_DENIED });
    return false;
  }
  return true;
};

const loadReactivatePending = async (operatorId: string) => {
  const row = await prisma.setting.findUnique({ where: { key: reactivateSettingKey(operatorId) } });
  return parseReactivatePending(row?.value);
};

const saveReactivatePending = async (operatorId: string, pending: ReturnType<typeof recordReactivateApproval> | null) => {
  const key = reactivateSettingKey(operatorId);
  if (!pending) {
    await prisma.setting.deleteMany({ where: { key } });
    return;
  }
  await prisma.setting.upsert({
    where: { key },
    create: { key, value: JSON.stringify(pending) },
    update: { value: JSON.stringify(pending) },
  });
};

const clientIp = (req: Request) => {
  const xf = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
  return xf || req.socket?.remoteAddress || null;
};

const writeAudit = async (
  req: Request,
  action: string,
  targetType: string,
  targetId: string | null,
  meta?: Record<string, unknown>
) => {
  const actor = (req as any).PlatformOperator;
  try {
    await prisma.platformAuditLog.create({
      data: {
        actorId: actor?.id || null,
        action,
        targetType,
        targetId,
        meta: (meta as any) || undefined,
        ip: clientIp(req)
      }
    });
  } catch {
    // Audit must never block the primary action.
  }
};

const mapOrgRow = (
  o: {
    id: string;
    name: string;
    phone: string;
    businessType: string;
    isActive: boolean;
    createdAt: Date;
    suspendedAt?: Date | null;
    suspendedReason?: string | null;
    suspendedByOperatorId?: string | null;
    platformFeePercent?: any;
    settlementMode?: string | null;
    settlementScheduleCron?: string | null;
    settlementDelayDays?: number | null;
    payoutMinIqd?: number | null;
    _count?: { staff: number; products: number; orders: number };
  },
  flags?: { verified?: boolean; topRated?: boolean; posEnabled?: boolean }
) => ({
  id: o.id,
  name: o.name,
  phone: o.phone,
  businessType: o.businessType,
  isActive: o.isActive,
  createdAt: o.createdAt,
  suspendedAt: o.suspendedAt ?? null,
  suspendedReason: o.suspendedReason ?? null,
  suspendedByOperatorId: o.suspendedByOperatorId ?? null,
  platformFeePercent: Number(o.platformFeePercent ?? 8),
  settlementMode: String(o.settlementMode || 'ON_DELIVERED'),
  settlementScheduleCron: o.settlementScheduleCron ?? null,
  settlementDelayDays: Number(o.settlementDelayDays ?? 0),
  payoutMinIqd: Number(o.payoutMinIqd ?? 0),
  publicId: (o as { publicId?: string | null }).publicId || null,
  verified: !!flags?.verified,
  topRated: !!flags?.topRated,
  posEnabled: !!flags?.posEnabled,
  users: o._count?.staff ?? 0,
  products: o._count?.products ?? 0,
  orders: o._count?.orders ?? 0
});

export const platformAuthorize = async (req: Request, res: Response, next: NextFunction) => {
  try {
    let operatorId: string | null = null;

    const authHeader = String(req.headers.authorization || '');
    if (authHeader.toLowerCase().startsWith('bearer ')) {
      const token = authHeader.slice(7).trim();
      try {
        const decoded: any = jwt.verify(token, ENV.JWT_SECRET, { algorithms: ['HS256'] });
        if (decoded?.typ === PLATFORM_JWT_TYP && decoded?.platformOperatorId) {
          operatorId = String(decoded.platformOperatorId);
        }
      } catch {
        return res.status(401).json({ error: 'Platform session expired', errorKey: 'err_platform_session_expired' });
      }
    }

    if (!operatorId) {
      const sess = readPlatformSession(req);
      if (sess?.u) operatorId = String(sess.u);
    }

    if (!operatorId) {
      return res.status(401).json({ error: 'Platform sign-in required', errorKey: 'err_platform_signin_required' });
    }

    const user = await prisma.platformOperator.findUnique({
      where: { id: operatorId },
      select: {
        id: true,
        email: true,
        name: true,
        phone: true,
        role: true,
        isActive: true,
        permissions: true,
        mfaEnabled: true,
        dataLane: true
      } as any
    });
    if (!user || !opsSessionAllowed(user)) {
      return res.status(401).json({ error: 'Platform session expired', errorKey: 'err_platform_session_expired' });
    }
    const dataLane =
      String((user as any).dataLane || 'PUBLIC').toUpperCase() === 'TEST' ? 'TEST' : 'PUBLIC';
    (req as any).PlatformOperator = {
      ...user,
      dataLane,
      permissions: Array.isArray((user as any).permissions) ? (user as any).permissions : []
    };
    (req as any).dataLane = dataLane;
    next();
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Platform auth failed' });
  }
};

export class PlatformController {
  static async login(req: Request, res: Response) {
    try {
      const email = String(req.body?.email || '').trim().toLowerCase();
      const password = String(req.body?.password || '');
      if (!email || !password) {
        return res.status(400).json({ error: 'Email and password are required', errorKey: 'err_email_password_required' });
      }

      const user = await prisma.platformOperator.findUnique({ where: { email } });
      if (!user) {
        return res.status(401).json({ error: 'Invalid credentials', errorKey: 'toast_login_invalid' });
      }
      if (!(await verifyPassword(password, user.passwordHash))) {
        return res.status(401).json({ error: 'Invalid credentials', errorKey: 'toast_login_invalid' });
      }

      // Deactivated allowlisted owner: password login records their reactivation
      // approval. Do not issue a session until both owners have approved.
      if (!user.isActive && isOpsOwnerEmail(user.email)) {
        const existing = await loadReactivatePending(user.id);
        if (!existing) {
          return res.status(401).json({ error: 'Invalid credentials', errorKey: 'toast_login_invalid' });
        }
        const pending = recordReactivateApproval(existing, user.email, {
          deactivatedByEmail: existing.deactivatedByEmail,
          deactivatedAt: existing.deactivatedAt,
        });
        await saveReactivatePending(user.id, pending);
        if (!bothOwnersApproved(pending)) {
          return res.status(401).json({
            ...OPS_REACTIVATE_PENDING,
            pendingApprovals: pending.approvals.map((a) => a.email),
            needed: ['rand.bahadinpsn@gmail.com', 'shankarmardan2@gmail.com'],
          });
        }
        await prisma.platformOperator.update({
          where: { id: user.id },
          data: { isActive: true },
        });
        await saveReactivatePending(user.id, null);
        const activeUser = { ...user, isActive: true };
        clearOrgSessionCookie(res);
        setPlatformSessionCookie(res, { id: activeUser.id, role: activeUser.role });
        const token = issuePlatformToken({
          id: activeUser.id,
          role: activeUser.role,
          dataLane: (activeUser as any).dataLane
        });
        return res.json({
          status: 'ok',
          token,
          user: publicOperator(activeUser as any),
          redirectTo: '/downloads',
        });
      }

      if (!opsSessionAllowed(user)) {
        return res.status(401).json({ ...OPS_DENIED });
      }

      // TOTP challenge when enabled
      if ((user as any).mfaEnabled && (user as any).mfaSecret) {
        const code = String(req.body?.totpCode || req.body?.otp || '').trim();
        if (!code) {
          return res.json({
            status: 'mfa_required',
            methods: { totp: true },
            challenge: 'totp'
          });
        }
        const { verifyTotpCode } = await import('../services/totpService.js');
        if (!verifyTotpCode((user as any).mfaSecret, code)) {
          return res.status(401).json({ error: 'Invalid authenticator code', errorKey: 'err_totp_invalid' });
        }
      }

      clearOrgSessionCookie(res);
      setPlatformSessionCookie(res, { id: user.id, role: user.role });
      const token = issuePlatformToken({
        id: user.id,
        role: user.role,
        dataLane: (user as any).dataLane
      });

      res.json({
        status: 'ok',
        token,
        user: publicOperator(user as any),
        redirectTo: '/downloads'
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async logout(_req: Request, res: Response) {
    clearPlatformSessionCookie(res);
    res.json({ status: 'ok' });
  }

  /** Platform phone sign-in start. OTPIQ WhatsApp, then SMS. */
  static async sendLoginOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({
          error: 'Valid phone is required',
          errorKey: 'err_phone_required'
        });
      }
      const digits = phone.replace(/\D/g, '');
      const users = await prisma.platformOperator.findMany({
        where: { isActive: true, phone: { not: null } },
        select: { id: true, phone: true, email: true, name: true, role: true, isActive: true, mfaEnabled: true, permissions: true }
      });
      const user = users.find((u) => {
        const n = normalizeIraqPhone(String(u.phone || ''));
        return n === phone || n === digits || String(u.phone || '').replace(/\D/g, '') === digits;
      });
      if (!user) {
        return res.status(404).json({
          error: 'No account found for this phone.',
          errorKey: 'err_phone_not_registered'
        });
      }
      if (!opsSessionAllowed(user)) {
        return res.status(401).json({ ...OPS_DENIED });
      }
      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: 'admin',
        purpose: 'login'
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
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

  /** Platform phone sign-in complete. */
  static async verifyLoginOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      const code = String(req.body?.code || req.body?.otp || '').trim();
      if (!phone) {
        return res.status(400).json({ error: 'Phone required', errorKey: 'err_phone_required' });
      }
      if (!code) {
        return res.status(400).json({ error: 'Code required', errorKey: 'err_otp_required' });
      }
      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({ error: 'Invalid or expired code', errorKey: 'err_otp_invalid' });
      }
      const digits = phone.replace(/\D/g, '');
      const users = await prisma.platformOperator.findMany({
        where: { isActive: true, phone: { not: null } }
      });
      const user = users.find((u) => {
        const n = normalizeIraqPhone(String(u.phone || ''));
        return n === phone || n === digits || String(u.phone || '').replace(/\D/g, '') === digits;
      });
      if (!user) {
        return res.status(404).json({
          error: 'No account found for this phone.',
          errorKey: 'err_phone_not_registered'
        });
      }
      if (!opsSessionAllowed(user)) {
        return res.status(401).json({ ...OPS_DENIED });
      }

      // Authenticator when enrolled — same bar as password login.
      if ((user as any).mfaEnabled && (user as any).mfaSecret) {
        const totpCode = String(req.body?.totpCode || req.body?.otpCode || '').trim();
        if (!totpCode) {
          const mfaToken = jwt.sign(
            { typ: 'platform_mfa', operatorId: user.id },
            ENV.JWT_SECRET,
            { expiresIn: '10m' }
          );
          return res.json({
            status: 'mfa_required',
            mfaToken,
            methods: { totp: true },
            challenge: 'totp'
          });
        }
        const { verifyTotpCode } = await import('../services/totpService.js');
        if (!verifyTotpCode((user as any).mfaSecret, totpCode)) {
          return res.status(401).json({
            error: 'Invalid authenticator code',
            errorKey: 'err_totp_invalid'
          });
        }
      }

      clearOrgSessionCookie(res);
      setPlatformSessionCookie(res, { id: user.id, role: user.role });
      const jwtToken = issuePlatformToken({
        id: user.id,
        role: user.role,
        dataLane: (user as any).dataLane
      });
      res.json({
        status: 'ok',
        token: jwtToken,
        user: publicOperator(user as any),
        redirectTo: '/downloads'
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: err.message,
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Complete platform authenticator after phone sign-in MFA challenge. */
  static async verifyLoginMfa(req: Request, res: Response) {
    try {
      const mfaToken = String(req.body?.mfaToken || '').trim();
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      let operatorId = '';
      try {
        const decoded: any = jwt.verify(mfaToken, ENV.JWT_SECRET, { algorithms: ['HS256'] });
        if (decoded?.typ === 'platform_mfa' && decoded?.operatorId) {
          operatorId = String(decoded.operatorId);
        }
      } catch {
        return res.status(400).json({
          error: '2FA challenge expired. Sign in again.',
          errorKey: 'err_2fa_expired'
        });
      }
      if (!operatorId || !code) {
        return res.status(400).json({
          error: 'Authenticator code required',
          errorKey: 'err_totp_required'
        });
      }
      const user = await prisma.platformOperator.findUnique({ where: { id: operatorId } });
      if (!user || !user.isActive) {
        return res.status(404).json({
          error: 'No account found',
          errorKey: 'err_phone_not_registered'
        });
      }
      if (!opsSessionAllowed(user)) {
        return res.status(401).json({ ...OPS_DENIED });
      }
      if (!(user as any).mfaEnabled || !(user as any).mfaSecret) {
        return res.status(400).json({
          error: 'Authenticator is not enabled',
          errorKey: 'err_authenticator_unavailable'
        });
      }
      const { verifyTotpCode } = await import('../services/totpService.js');
      if (!verifyTotpCode((user as any).mfaSecret, code)) {
        return res.status(401).json({
          error: 'Invalid authenticator code',
          errorKey: 'err_totp_invalid'
        });
      }
      clearOrgSessionCookie(res);
      setPlatformSessionCookie(res, { id: user.id, role: user.role });
      const jwtToken = issuePlatformToken({
        id: user.id,
        role: user.role,
        dataLane: (user as any).dataLane
      });
      res.json({
        status: 'ok',
        token: jwtToken,
        user: publicOperator(user as any),
        redirectTo: '/downloads'
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      res.status(status).json({
        error: err.message,
        errorKey: err.errorKey || 'err_generic'
      });
    }
  }

  /** Phone verify when creating/updating operators (admin signup/onboarding). */
  static async sendSignupOtp(req: Request, res: Response) {
    try {
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const started = await startPhoneVerification({
        phoneRaw,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: 'admin',
        purpose: 'signup'
      });
      res.json({
        status: 'ok',
        mode: 'otp',
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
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

  static async me(req: Request, res: Response) {
    const user = (req as any).PlatformOperator;
    res.json({ status: 'ok', user });
  }

  static async changePassword(req: Request, res: Response) {
    try {
      const actor = (req as any).PlatformOperator;
      const currentPassword = String(req.body?.currentPassword || '');
      const newPassword = String(req.body?.newPassword || '');
      if (!currentPassword || !newPassword) {
        return res.status(400).json({ error: 'Current and new password are required', errorKey: 'err_password_required' });
      }
      if (newPassword.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }
      const row = await prisma.platformOperator.findUnique({ where: { id: actor.id } });
      if (!row || !(await verifyPassword(currentPassword, row.passwordHash))) {
        return res.status(401).json({ error: 'Current password is incorrect', errorKey: 'err_current_password_invalid' });
      }
      await prisma.platformOperator.update({
        where: { id: actor.id },
        data: { passwordHash: await bcrypt.hash(newPassword, 10) }
      });
      await writeAudit(req, 'operator.change_password', 'PlatformOperator', actor.id);
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listOrganizations(req: Request, res: Response) {
    try {
      const q = String(req.query.q || '').trim();
      const businessType = String(req.query.businessType || '').trim().toUpperCase();
      const isActiveRaw = req.query.isActive;
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 50));
      const lane = requestDataLane(req as any);

      const where: any = sellerLaneWhere(lane);
      if (q) {
        const matchedIds = await sellerIdsForQuery(q);
        where.OR = [
          { name: { contains: q, mode: 'insensitive' } },
          { phone: { contains: q } },
          ...(matchedIds.length ? [{ id: { in: matchedIds } }] : [])
        ];
      }
      if (['JWMLA_SELLER', 'MWFRED_SELLER', 'DIVIDER'].includes(businessType)) {
        where.businessType = businessType;
      }
      if (isActiveRaw === 'true' || isActiveRaw === 'false') {
        where.isActive = isActiveRaw === 'true';
      }

      const [total, orgs] = await Promise.all([
        prisma.seller.count({ where }),
        prisma.seller.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: {
            _count: { select: { staff: true, products: true, orders: true } }
          }
        })
      ]);

      const codes = await publicIdsFor('sellers', orgs.map((o) => o.id));
      const withFlags = await Promise.all(
        orgs.map(async (o) =>
          mapOrgRow({ ...(o as any), publicId: codes.get(o.id) || null }, await loadSellerFlags(o.id))
        )
      );

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        organizations: withFlags
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async getOrganization(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const lane = requestDataLane(req as any);
      const org = await prisma.seller.findUnique({
        where: { id },
        include: {
          _count: { select: { staff: true, products: true, orders: true } },
          staff: {
            orderBy: { createdAt: 'desc' },
            take: 50,
            select: {
              id: true,
              email: true,
              name: true,
              role: true,
              isActive: true,
              status: true,
              createdAt: true
            }
          },
          orders: {
            orderBy: { createdAt: 'desc' },
            take: 20,
            select: {
              id: true,
              status: true,
              customerName: true,
              phone: true,
              totalUsd: true,
              codAmountIqd: true,
              paymentMethod: true,
              paymentStatus: true,
              createdAt: true
            }
          }
        }
      });
      if (!org || String((org as any).dataLane || 'PUBLIC') !== lane) {
        return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });
      }

      const flags = await loadSellerFlags(org.id);
      const codes = await publicIdsFor('sellers', [org.id]);
      res.json({
        status: 'ok',
        organization: {
          ...mapOrgRow({ ...(org as any), publicId: codes.get(org.id) || null }, flags),
          staff: org.staff,
          recentOrders: org.orders.map((o) => ({
            id: o.id,
            status: o.status,
            customerName: o.customerName,
            phone: o.phone,
            totalIqd: Number(o.codAmountIqd ?? o.totalUsd ?? 0),
            paymentMethod: o.paymentMethod,
            paymentStatus: o.paymentStatus,
            createdAt: o.createdAt
          }))
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async updateOrganization(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '');
      const org = await prisma.seller.findUnique({ where: { id } });
      if (!org) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });

      const data: any = {};
      if (req.body?.name !== undefined) {
        const name = String(req.body.name || '').trim();
        if (!name) return res.status(400).json({ error: 'Seller name is required', errorKey: 'err_seller_name_required' });
        const clash = await prisma.seller.findFirst({ where: { name, NOT: { id } } });
        if (clash) return res.status(400).json({ error: 'Seller name already exists', errorKey: 'err_seller_name_exists' });
        data.name = name;
      }
      if (req.body?.phone !== undefined) {
        data.phone = String(req.body.phone || '').trim() || org.phone;
      }
      if (req.body?.businessType !== undefined) {
        const allowedTypes = new Set(['JWMLA_SELLER', 'MWFRED_SELLER', 'DIVIDER']);
        const rawType = String(req.body.businessType || '').trim().toUpperCase();
        if (!allowedTypes.has(rawType)) {
          return res.status(400).json({ error: 'Invalid business type', errorKey: 'err_invalid_business_type' });
        }
        data.businessType = rawType;
      }
      if (req.body?.platformFeePercent !== undefined) {
        const fee = Number(req.body.platformFeePercent);
        if (!Number.isFinite(fee) || fee < 0 || fee > 100) {
          return res.status(400).json({ error: 'Invalid platformFeePercent', errorKey: 'err_validation' });
        }
        data.platformFeePercent = fee;
      }
      if (req.body?.settlementMode !== undefined) {
        const mode = String(req.body.settlementMode || '').trim().toUpperCase();
        if (!['ON_DELIVERED', 'SCHEDULED', 'BOTH'].includes(mode)) {
          return res.status(400).json({ error: 'Invalid settlementMode', errorKey: 'err_validation' });
        }
        data.settlementMode = mode;
      }
      if (req.body?.settlementScheduleCron !== undefined) {
        data.settlementScheduleCron = String(req.body.settlementScheduleCron || '').trim() || null;
      }
      if (req.body?.settlementDelayDays !== undefined) {
        const d = Math.max(0, Math.min(90, Number(req.body.settlementDelayDays) || 0));
        data.settlementDelayDays = d;
      }
      if (req.body?.payoutMinIqd !== undefined) {
        data.payoutMinIqd = Math.max(0, Math.round(Number(req.body.payoutMinIqd) || 0));
      }

      const updated = await prisma.seller.update({
        where: { id },
        data,
        include: { _count: { select: { staff: true, products: true, orders: true } } }
      });
      await writeAudit(req, 'organization.update', 'Seller', id, data);
      const flags = await loadSellerFlags(id);
      res.json({ status: 'ok', organization: mapOrgRow(updated as any, flags) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createOrganization(req: Request, res: Response) {
    try {
      const name = String(req.body?.name || '').trim();
      const phone = String(req.body?.phone || '').trim();
      if (!phone) {
        return res.status(400).json({ error: 'Seller phone is required', errorKey: 'err_phone_required' });
      }
      const { parseBusinessTypeForAdmin, DEFAULT_NEW_SELLER_TYPE } = await import(
        '../services/sellerBusinessTypes.js'
      );
      const businessType = parseBusinessTypeForAdmin(
        req.body?.businessType,
        DEFAULT_NEW_SELLER_TYPE
      );
      if (!name) return res.status(400).json({ error: 'Seller name is required', errorKey: 'err_seller_name_required' });

      const existing = await prisma.seller.findUnique({ where: { name } });
      if (existing) return res.status(400).json({ error: 'Seller name already exists', errorKey: 'err_seller_name_exists' });

      const org = await prisma.seller.create({
        data: { name, phone, businessType, isActive: true }
      });

      const ownerEmail = String(req.body?.ownerEmail || '').trim().toLowerCase();
      const ownerPassword = String(req.body?.ownerPassword || '');
      const ownerName = String(req.body?.ownerName || 'Owner').trim() || 'Owner';
      let storeOwner: { id: string; email: string } | null = null;

      if (ownerEmail && ownerPassword) {
        if (ownerPassword.length < 6) {
          return res.status(400).json({ error: 'Seller owner password must be at least 6 characters', errorKey: 'err_seller_owner_password_min' });
        }
        const taken = await prisma.sellerStaff.findUnique({ where: { email: ownerEmail } });
        if (taken) {
          await ensureStaffStore(taken.id, org.id, 'OWNER');
          if (!taken.sellerId) await applyActiveStore(taken.id, org.id);
          storeOwner = { id: taken.id, email: taken.email };
        } else {
          const user = await prisma.sellerStaff.create({
            data: {
              email: ownerEmail,
              name: ownerName,
              passwordHash: await bcrypt.hash(ownerPassword, 10),
              role: 'SUPER_ADMIN',
              sellerId: org.id
            }
          });
          await ensureStaffStore(user.id, org.id, 'OWNER');
          storeOwner = { id: user.id, email: user.email };
        }
      }

      await writeAudit(req, 'organization.create', 'Seller', org.id, {
        name: org.name,
        businessType: org.businessType,
        storeOwnerEmail: storeOwner?.email || null
      });
      try {
        const { writeSellerForensic } = await import('../services/sellerForensic.js');
        await writeSellerForensic({
          sellerId: org.id,
          action: 'SELLER_REGISTER',
          req,
          operatorId: String((req as any).user?.id || '') || null,
          metadata: {
            source: 'platform.createOrganization',
            businessType: org.businessType,
            storeOwnerEmail: storeOwner?.email || null
          }
        });
      } catch { /* ignore */ }

      res.status(201).json({ status: 'ok', organization: org, storeOwner });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createStoreOwner(req: Request, res: Response) {
    try {
      const orgId = String(req.params.id || '');
      const email = String(req.body?.email || '').trim().toLowerCase();
      const password = String(req.body?.password || '');
      const name = String(req.body?.name || 'Owner').trim() || 'Owner';
      const storeRole = parseStoreRole(req.body?.storeRole || 'OWNER');
      if (!orgId || !email) {
        return res.status(400).json({ error: 'Seller and email are required', errorKey: 'err_seller_email_password_required' });
      }
      if (password && password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }

      const org = await prisma.seller.findUnique({ where: { id: orgId } });
      if (!org) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });

      const taken = await prisma.sellerStaff.findUnique({ where: { email } });
      if (taken) {
        const data: { passwordHash?: string; name?: string } = {};
        if (password) data.passwordHash = await bcrypt.hash(password, 10);
        if (name && name.toLowerCase() !== 'owner') data.name = name.slice(0, 80);
        if (Object.keys(data).length) {
          await prisma.sellerStaff.update({ where: { id: taken.id }, data });
        }
        await ensureStaffStore(taken.id, org.id, storeRole);
        if (!taken.sellerId) await applyActiveStore(taken.id, org.id);
        await writeAudit(req, 'organization.attach_staff', 'Seller', org.id, {
          email: taken.email,
          staffId: taken.id,
          storeRole
        });
        return res.json({
          status: 'ok',
          attached: true,
          user: { id: taken.id, email: taken.email, name: taken.name, role: taken.role, sellerId: taken.sellerId || org.id, storeRole }
        });
      }
      if (password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }

      const user = await prisma.sellerStaff.create({
        data: {
          email,
          name,
          passwordHash: await bcrypt.hash(password, 10),
          role: rankForStoreRole(storeRole),
          sellerId: org.id
        }
      });
      await ensureStaffStore(user.id, org.id, storeRole);

      await writeAudit(req, 'organization.add_owner', 'Seller', org.id, { email: user.email, staffId: user.id, storeRole });

      res.status(201).json({
        status: 'ok',
        user: { id: user.id, email: user.email, name: user.name, role: user.role, sellerId: org.id, storeRole }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async setOrganizationActive(req: Request, res: Response) {
    try {
      const actor = (req as any).PlatformOperator;
      const id = String(req.params.id || '');
      const isActive = Boolean(req.body?.isActive);
      const reason = String(req.body?.reason || '').trim() || null;

      if (!isActive && !opsSessionAllowed(actor)) {
        return res.status(403).json({ ...OPS_DENIED });
      }
      if (!isActive && !reason) {
        return res.status(400).json({ error: 'Suspension reason is required', errorKey: 'err_suspend_reason_required' });
      }

      const org = await prisma.seller.update({
        where: { id },
        data: isActive
          ? {
              isActive: true,
              suspendedAt: null,
              suspendedReason: null,
              suspendedByOperatorId: null
            }
          : {
              isActive: false,
              suspendedAt: new Date(),
              suspendedReason: reason,
              suspendedByOperatorId: actor.id
            }
      });

      await writeAudit(req, isActive ? 'organization.activate' : 'organization.suspend', 'Seller', id, {
        reason
      });

      res.json({
        status: 'ok',
        organization: {
          id: org.id,
          isActive: org.isActive,
          suspendedAt: org.suspendedAt,
          suspendedReason: org.suspendedReason,
          suspendedByOperatorId: org.suspendedByOperatorId
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listOwners(_req: Request, res: Response) {
    try {
      const owners = await prisma.platformOperator.findMany({
        orderBy: { createdAt: 'desc' },
        select: {
          id: true,
          email: true,
          name: true,
          phone: true,
          role: true,
          isActive: true,
          createdAt: true
        }
      });
      res.json({ status: 'ok', owners });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createOwner(req: Request, res: Response) {
    try {
      if (!requireOwner(req, res)) return;

      const email = String(req.body?.email || '').trim().toLowerCase();
      const password = String(req.body?.password || '');
      const name = String(req.body?.name || '').trim();
      const phone = String(req.body?.phone || '').trim() || null;
      const roleRaw = String(req.body?.role || 'STAFF').trim().toUpperCase();
      let role = (roleRaw === 'OWNER' ? 'OWNER' : 'STAFF') as 'OWNER' | 'STAFF';
      // Ops door: OWNER role is only for the two allowlisted emails. Never create a third owner.
      if (role === 'OWNER' && !isOpsOwnerEmail(email)) {
        return res.status(403).json({ ...OPS_DENIED });
      }
      if (!isOpsOwnerEmail(email)) {
        role = 'STAFF';
      }

      if (!email || !password || !name) {
        return res.status(400).json({ error: 'Name, email, and password are required', errorKey: 'err_name_email_password_required' });
      }
      if (password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }

      let phoneNorm: string | null = null;
      if (phone) {
        phoneNorm = normalizeIraqPhone(phone);
        if (!phoneNorm || phoneNorm.length < 12) {
          return res.status(400).json({
            error: 'Valid phone is required',
            errorKey: 'err_phone_required'
          });
        }
        const code = String(req.body?.code || req.body?.otp || '').trim();
        if (!code) {
          return res.status(400).json({
            error: 'Phone verification code is required',
            errorKey: 'err_otp_required'
          });
        }
        const ok = await consumePhoneOtpCode(phoneNorm, code);
        if (!ok) {
          return res.status(400).json({
            error: 'Invalid or expired code',
            errorKey: 'err_otp_invalid'
          });
        }
      }

      const existing = await prisma.platformOperator.findUnique({ where: { email } });
      if (existing) return res.status(400).json({ error: 'Platform email already in use', errorKey: 'err_platform_email_in_use' });

      const user = await prisma.platformOperator.create({
        data: {
          email,
          name,
          phone: phoneNorm || phone,
          passwordHash: await bcrypt.hash(password, 10),
          role
        }
      });

      await writeAudit(req, 'operator.create', 'PlatformOperator', user.id, { email, role });

      res.status(201).json({
        status: 'ok',
        owner: publicOperator({ ...user, createdAt: user.createdAt })
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async updateOwner(req: Request, res: Response) {
    try {
      if (!requireOwner(req, res)) return;
      const id = String(req.params.id || '');
      const row = await prisma.platformOperator.findUnique({ where: { id } });
      if (!row) return res.status(404).json({ error: 'Operator not found', errorKey: 'err_operator_not_found' });

      const data: any = {};
      if (req.body?.name !== undefined) {
        const name = String(req.body.name || '').trim();
        if (!name) return res.status(400).json({ error: 'Name is required', errorKey: 'err_name_required' });
        data.name = name;
      }
      if (req.body?.phone !== undefined) {
        data.phone = String(req.body.phone || '').trim() || null;
      }
      if (req.body?.role !== undefined) {
        const roleRaw = String(req.body.role || '').trim().toUpperCase();
        const nextRole = roleRaw === 'OWNER' ? 'OWNER' : 'STAFF';
        if (nextRole === 'OWNER' && !isOpsOwnerEmail(row.email)) {
          return res.status(403).json({ ...OPS_DENIED });
        }
        // Never demote an allowlisted ops owner to STAFF via update — use deactivate instead.
        if (isOpsOwnerEmail(row.email) && nextRole !== 'OWNER') {
          return res.status(403).json({
            error: 'Ops owners cannot be demoted; deactivate instead',
            errorKey: 'err_ops_cannot_demote_owner',
          });
        }
        data.role = nextRole;
      }
      if (req.body?.permissions !== undefined) {
        const perms = Array.isArray(req.body.permissions)
          ? req.body.permissions.map((p: any) => String(p).trim()).filter(Boolean)
          : [];
        data.permissions = perms;
      }

      const updated = await prisma.platformOperator.update({ where: { id }, data });
      await writeAudit(req, 'operator.update', 'PlatformOperator', id, data);
      res.json({ status: 'ok', owner: publicOperator({ ...updated, createdAt: updated.createdAt } as any) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async setOwnerActive(req: Request, res: Response) {
    try {
      if (!requireOwner(req, res)) return;
      const actor = (req as any).PlatformOperator;
      const id = String(req.params.id || '');
      if (id === actor.id) {
        return res.status(400).json({ error: 'Cannot deactivate your own account', errorKey: 'err_cannot_deactivate_self' });
      }
      const target = await prisma.platformOperator.findUnique({ where: { id } });
      if (!target) {
        return res.status(404).json({ error: 'Operator not found', errorKey: 'err_operator_not_found' });
      }
      // Neither owner may delete the other — only deactivate / dual-approve reactivate.
      if (req.body?.delete === true || String(req.body?.action || '').toLowerCase() === 'delete') {
        return res.status(403).json({
          error: 'Owners cannot delete each other',
          errorKey: 'err_ops_cannot_delete_owner',
        });
      }

      const isActive = Boolean(req.body?.isActive);

      // Immediate deactivate of the other ops owner (or any operator).
      if (!isActive) {
        const updated = await prisma.platformOperator.update({
          where: { id },
          data: { isActive: false },
        });
        if (isOpsOwnerEmail(target.email)) {
          await saveReactivatePending(id, {
            deactivatedAt: new Date().toISOString(),
            deactivatedByEmail: String(actor.email || ''),
            approvals: [],
          });
        } else {
          await saveReactivatePending(id, null);
        }
        await writeAudit(req, 'operator.deactivate', 'PlatformOperator', id);
        return res.json({ status: 'ok', owner: publicOperator({ ...updated, createdAt: updated.createdAt }) });
      }

      // Reactivate: allowlisted ops owners need both approvals after the latest deactivate.
      if (isOpsOwnerEmail(target.email)) {
        const existing = await loadReactivatePending(id);
        const pending = recordReactivateApproval(existing, String(actor.email || ''), {
          deactivatedByEmail: existing?.deactivatedByEmail || String(actor.email || ''),
          deactivatedAt: existing?.deactivatedAt,
        });
        await saveReactivatePending(id, pending);
        if (!bothOwnersApproved(pending)) {
          await writeAudit(req, 'operator.reactivate_pending', 'PlatformOperator', id, {
            approvals: pending.approvals.map((a) => a.email),
          });
          return res.status(202).json({
            ...OPS_REACTIVATE_PENDING,
            pendingApprovals: pending.approvals.map((a) => a.email),
            needed: ['rand.bahadinpsn@gmail.com', 'shankarmardan2@gmail.com'],
            owner: publicOperator({ ...target, createdAt: target.createdAt }),
          });
        }
        const updated = await prisma.platformOperator.update({
          where: { id },
          data: { isActive: true },
        });
        await saveReactivatePending(id, null);
        await writeAudit(req, 'operator.activate', 'PlatformOperator', id);
        return res.json({ status: 'ok', owner: publicOperator({ ...updated, createdAt: updated.createdAt }) });
      }

      const updated = await prisma.platformOperator.update({
        where: { id },
        data: { isActive: true },
      });
      await writeAudit(req, 'operator.activate', 'PlatformOperator', id);
      res.json({ status: 'ok', owner: publicOperator({ ...updated, createdAt: updated.createdAt }) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async resetOwnerPassword(req: Request, res: Response) {
    try {
      if (!requireOwner(req, res)) return;
      const id = String(req.params.id || '');
      const password = String(req.body?.password || '');
      if (password.length < 6) {
        return res.status(400).json({ error: 'Password must be at least 6 characters', errorKey: 'err_password_min_6' });
      }
      await prisma.platformOperator.update({
        where: { id },
        data: { passwordHash: await bcrypt.hash(password, 10) }
      });
      await writeAudit(req, 'operator.reset_password', 'PlatformOperator', id);
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async dashboard(req: Request, res: Response) {
    try {
      const days = Math.min(90, Math.max(7, Number(req.query.days) || 30));
      const now = Date.now();
      const since = new Date(now - days * 24 * 60 * 60 * 1000);
      const prevSince = new Date(now - days * 2 * 24 * 60 * 60 * 1000);
      const prevUntil = since;

      const paidWhere = (from: Date, to?: Date) => ({
        createdAt: to ? { gte: from, lt: to } : { gte: from },
        OR: [{ paymentStatus: 'PAID' }, { paymentMethod: 'COD', status: 'DELIVERED' }]
      });

      const [
        totalOrgs,
        activeOrgs,
        suspendedOrgs,
        newOrgs,
        orderAgg,
        paidAgg,
        recentOrgs,
        statusGroups,
        methodGroups,
        topSellers,
        prevOrderAgg,
        prevPaidAgg,
        prevNewOrgs,
        prevActiveOrgs,
        periodOrders,
        heldMoney,
        releasableMoney,
        feeAgg,
        pendingPayouts
      ] = await Promise.all([
        prisma.seller.count(),
        prisma.seller.count({ where: { isActive: true } }),
        prisma.seller.count({ where: { isActive: false } }),
        prisma.seller.count({ where: { createdAt: { gte: since } } }),
        prisma.order.aggregate({
          where: { createdAt: { gte: since } },
          _count: { _all: true },
          _sum: { codAmountIqd: true, totalUsd: true }
        }),
        prisma.order.aggregate({
          where: paidWhere(since) as any,
          _sum: { codAmountIqd: true }
        }),
        prisma.seller.findMany({
          where: { createdAt: { gte: since } },
          orderBy: { createdAt: 'asc' },
          select: { createdAt: true }
        }),
        prisma.order.groupBy({
          by: ['status'],
          where: { createdAt: { gte: since } },
          _count: { _all: true }
        }),
        prisma.order.groupBy({
          by: ['paymentMethod'],
          where: { createdAt: { gte: since } },
          _count: { _all: true }
        }),
        prisma.order.groupBy({
          by: ['sellerId'],
          where: { createdAt: { gte: since }, sellerId: { not: null } },
          _count: { _all: true },
          _sum: { codAmountIqd: true },
          orderBy: { _count: { sellerId: 'desc' } },
          take: 10
        }),
        prisma.order.aggregate({
          where: { createdAt: { gte: prevSince, lt: prevUntil } },
          _count: { _all: true }
        }),
        prisma.order.aggregate({
          where: paidWhere(prevSince, prevUntil) as any,
          _sum: { codAmountIqd: true }
        }),
        prisma.seller.count({
          where: { createdAt: { gte: prevSince, lt: prevUntil } }
        }),
        prisma.seller.count({
          where: { isActive: true, createdAt: { lt: prevUntil } }
        }),
        prisma.order.findMany({
          where: { createdAt: { gte: since } },
          select: { createdAt: true, codAmountIqd: true, paymentStatus: true, paymentMethod: true, status: true }
        }),
        (prisma as any).orderSettlement.aggregate({
          where: { status: 'HELD' },
          _sum: { netSellerIqd: true },
          _count: { _all: true }
        }),
        (prisma as any).orderSettlement.aggregate({
          where: { status: 'RELEASABLE' },
          _sum: { netSellerIqd: true },
          _count: { _all: true }
        }),
        (prisma as any).platformLedgerEntry.aggregate({
          where: { accountType: 'PLATFORM_REVENUE' },
          _sum: { netIqd: true }
        }),
        (prisma as any).payoutRequest.aggregate({
          where: { status: { in: ['PENDING', 'PROCESSING'] } },
          _sum: { amountIqd: true },
          _count: { _all: true }
        })
      ]);

      const byDay: Record<string, number> = {};
      for (const o of recentOrgs) {
        const key = o.createdAt.toISOString().slice(0, 10);
        byDay[key] = (byDay[key] || 0) + 1;
      }
      const orgsOverTime = Object.entries(byDay)
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([date, count]) => ({ date, count }));

      // Fill every day in range for orders/GMV series
      const ordersBucket: Record<string, { count: number; gmvIqd: number }> = {};
      for (let i = 0; i < days; i++) {
        const d = new Date(since.getTime() + i * 24 * 60 * 60 * 1000);
        const key = d.toISOString().slice(0, 10);
        ordersBucket[key] = { count: 0, gmvIqd: 0 };
      }
      for (const o of periodOrders) {
        const key = o.createdAt.toISOString().slice(0, 10);
        if (!ordersBucket[key]) ordersBucket[key] = { count: 0, gmvIqd: 0 };
        ordersBucket[key].count += 1;
        const paid =
          o.paymentStatus === 'PAID' ||
          (o.paymentMethod === 'COD' && o.status === 'DELIVERED');
        if (paid) ordersBucket[key].gmvIqd += Number(o.codAmountIqd || 0);
      }
      const ordersOverTime = Object.entries(ordersBucket)
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([date, v]) => ({ date, count: v.count, gmvIqd: v.gmvIqd }));

      const sellerIds = topSellers.map((t) => t.sellerId!).filter(Boolean);
      const sellerNames = sellerIds.length
        ? await prisma.seller.findMany({
            where: { id: { in: sellerIds } },
            select: { id: true, name: true }
          })
        : [];
      const nameMap = new Map(sellerNames.map((s) => [s.id, s.name]));

      const gmvIqd = Number(paidAgg._sum.codAmountIqd || orderAgg._sum.codAmountIqd || 0);

      res.json({
        status: 'ok',
        dashboard: {
          days,
          totalOrgs,
          activeOrgs,
          suspendedOrgs,
          newOrgs,
          ordersInPeriod: orderAgg._count._all,
          gmvIqd,
          orgsOverTime,
          ordersOverTime,
          ordersByStatus: statusGroups.map((g) => ({
            status: g.status,
            count: g._count._all
          })),
          ordersByPaymentMethod: methodGroups.map((g) => ({
            method: g.paymentMethod,
            count: g._count._all
          })),
          topSellers: topSellers.map((t) => ({
            sellerId: t.sellerId,
            sellerName: nameMap.get(t.sellerId!) || t.sellerId,
            orders: t._count._all,
            gmvIqd: Number(t._sum.codAmountIqd || 0)
          })),
          previousPeriod: {
            ordersInPeriod: prevOrderAgg._count._all,
            gmvIqd: Number(prevPaidAgg._sum.codAmountIqd || 0),
            newOrgs: prevNewOrgs,
            activeOrgs: prevActiveOrgs
          },
          money: {
            heldCount: heldMoney._count?._all || 0,
            heldNetIqd: Number(heldMoney._sum?.netSellerIqd || 0),
            releasableCount: releasableMoney._count?._all || 0,
            releasableNetIqd: Number(releasableMoney._sum?.netSellerIqd || 0),
            pendingPayoutCount: pendingPayouts._count?._all || 0,
            pendingPayoutIqd: Number(pendingPayouts._sum?.amountIqd || 0),
            feeRevenueIqd: Number(feeAgg._sum?.netIqd || 0)
          }
        }
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async auditLogs(req: Request, res: Response) {
    try {
      const page = Math.max(1, Number(req.query.page) || 1);
      const pageSize = Math.min(100, Math.max(1, Number(req.query.pageSize) || 50));
      const action = String(req.query.action || '').trim();
      const actorId = String(req.query.actorId || '').trim();
      const targetType = String(req.query.targetType || '').trim();
      const from = String(req.query.from || '').trim();
      const to = String(req.query.to || '').trim();
      const where: any = {};
      if (action) where.action = { contains: action };
      if (actorId) where.actorId = actorId;
      if (targetType) where.targetType = targetType;
      if (from || to) {
        where.createdAt = {};
        if (from) where.createdAt.gte = new Date(from);
        if (to) where.createdAt.lte = new Date(to);
      }

      const [total, rows] = await Promise.all([
        prisma.platformAuditLog.count({ where }),
        prisma.platformAuditLog.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          include: {
            actor: { select: { id: true, name: true, email: true, role: true } }
          }
        })
      ]);

      res.json({
        status: 'ok',
        page,
        pageSize,
        total,
        logs: rows.map((r: {
          id: string;
          action: string;
          targetType: string;
          targetId: string | null;
          meta: unknown;
          ip: string | null;
          createdAt: Date;
          actor: { id: string; name: string; email: string; role: string } | null;
        }) => ({
          id: r.id,
          action: r.action,
          targetType: r.targetType,
          targetId: r.targetId,
          meta: r.meta,
          ip: r.ip,
          createdAt: r.createdAt,
          actor: r.actor
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async search(req: Request, res: Response) {
    try {
      const q = String(req.query.q || '').trim();
      if (!q || q.length < 2) {
        return res.json({ status: 'ok', organizations: [] });
      }

      const matchedIds = await sellerIdsForQuery(q);
      const orgs = await prisma.seller.findMany({
        where: {
          OR: [
            { name: { contains: q, mode: 'insensitive' } },
            { phone: { contains: q } },
            ...(matchedIds.length ? [{ id: { in: matchedIds } }] : []),
            {
              staff: {
                some: {
                  OR: [
                    { email: { contains: q, mode: 'insensitive' } },
                    { name: { contains: q, mode: 'insensitive' } },
                    { phoneNumber: { contains: q } }
                  ]
                }
              }
            }
          ]
        },
        take: 20,
        orderBy: { createdAt: 'desc' },
        include: { _count: { select: { staff: true, products: true, orders: true } } }
      });

      const searchCodes = await publicIdsFor('sellers', orgs.map((o) => o.id));
      res.json({
        status: 'ok',
        organizations: orgs.map((o) =>
          mapOrgRow({ ...(o as any), publicId: searchCodes.get(o.id) || null })
        )
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/totp/setup */
  static async totpSetup(req: Request, res: Response) {
    try {
      const actor = (req as any).PlatformOperator;
      const { generateTotpSecret, totpUri } = await import('../services/totpService.js');
      const secret = generateTotpSecret();
      await prisma.platformOperator.update({
        where: { id: actor.id },
        data: { mfaSecret: secret, mfaEnabled: false } as any
      });
      const uri = totpUri(secret, actor.email);
      res.json({ status: 'ok', secret, uri, otpauthUrl: uri });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/totp/confirm */
  static async totpConfirm(req: Request, res: Response) {
    try {
      const actor = (req as any).PlatformOperator;
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      const row = await prisma.platformOperator.findUnique({ where: { id: actor.id } });
      if (!row || !(row as any).mfaSecret) {
        return res.status(400).json({ error: 'Setup TOTP first', errorKey: 'err_totp_setup_first' });
      }
      const { verifyTotpCode } = await import('../services/totpService.js');
      if (!verifyTotpCode((row as any).mfaSecret, code)) {
        return res.status(401).json({ error: 'Invalid authenticator code', errorKey: 'err_totp_invalid' });
      }
      await prisma.platformOperator.update({
        where: { id: actor.id },
        data: { mfaEnabled: true } as any
      });
      await writeAudit(req, 'operator.totp_enable', 'PlatformOperator', actor.id);
      res.json({ status: 'ok', mfaEnabled: true });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/platform/totp/disable */
  static async totpDisable(req: Request, res: Response) {
    try {
      const actor = (req as any).PlatformOperator;
      const code = String(req.body?.code || req.body?.totpCode || '').trim();
      const password = String(req.body?.password || '');
      const row = await prisma.platformOperator.findUnique({ where: { id: actor.id } });
      if (!row) return res.status(404).json({ error: 'Not found' });
      if (!(await verifyPassword(password, row.passwordHash))) {
        return res.status(401).json({ error: 'Invalid password', errorKey: 'err_current_password_invalid' });
      }
      if ((row as any).mfaEnabled && (row as any).mfaSecret) {
        const { verifyTotpCode } = await import('../services/totpService.js');
        if (!verifyTotpCode((row as any).mfaSecret, code)) {
          return res.status(401).json({ error: 'Invalid authenticator code', errorKey: 'err_totp_invalid' });
        }
      }
      await prisma.platformOperator.update({
        where: { id: actor.id },
        data: { mfaEnabled: false, mfaSecret: null } as any
      });
      await writeAudit(req, 'operator.totp_disable', 'PlatformOperator', actor.id);
      res.json({ status: 'ok', mfaEnabled: false });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
