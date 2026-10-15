import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';
import rateLimit from 'express-rate-limit';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import { clientIp } from '../utils/ipLookup.js';

const rateLimitKey = (req: Request) => clientIp(req) || req.ip || 'unknown';

/** Skip the global gateway bucket for paths that have dedicated limiters or are high-churn public reads. */
export const shouldSkipApiLimiter = (req: Request) => {
  const path = String(req.path || '');
  if (path === '/translations' || path.startsWith('/translations?')) return true;
  if (path === '/auth' || path.startsWith('/auth/')) return true;
  if (path === '/health' || path.startsWith('/health/')) return true;
  return false;
};

export const apiLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 600,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  skip: shouldSkipApiLimiter,
  message: { error: 'Too many requests. API gateway speed limit reached.', errorKey: 'err_rate_gateway' }
});

/** Stricter limiter for buyer auth (brute-force protection).
 * Shared NATs (many phones, one IP) need headroom for OTP send + verify. */
export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 80,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  message: { error: 'Too many auth attempts. Please try again later.', errorKey: 'err_rate_auth' }
});

/** Email OTP / contact form — roomy for shared household/café IPs. */
export const emailSendLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 120,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  message: {
    error: 'Too many email requests from this network. Please try again later.',
    errorKey: 'err_rate_email'
  }
});

/** Public storefront browse limiter. */
export const storefrontLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 300,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  message: { error: 'Too many requests. Please slow down.', errorKey: 'err_rate_slow' }
});

/** Stricter limiter for paid AI/embed search path. */
export const aiSearchLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 30,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  message: { error: 'Too many search requests. Please slow down.', errorKey: 'err_ai_rate' }
});

/** Payment webhook / IPN limiter (tighter than browse). */
export const webhookLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 60,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: rateLimitKey,
  validate: false,
  message: { error: 'Too many webhook requests.' }
});

export interface AuthenticatedRequest extends Request {
  user?: {
    id: string;
    role: string;
    email: string;
    sellerId?: string;
    apiKeyId?: string;
  };
}

function requireJwtSecret(): string {
  const secret = ENV.JWT_SECRET || process.env.JWT_SECRET || '';
  if (!secret || secret.length < 32) {
    throw new Error('JWT_SECRET must be set to a strong value (min 32 characters)');
  }
  return secret;
}

export const authorizeRoles = (allowedRoles: string[]) => {
  return (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ error: 'Bearer token verification required.', errorKey: 'err_bearer_required' });
    }

    const token = authHeader.split(' ')[1];

    let secret: string;
    try {
      secret = requireJwtSecret();
    } catch {
      return res.status(500).json({ error: 'Server auth misconfigured.', errorKey: 'err_server_auth_misconfigured' });
    }

    jwt.verify(token, secret, { algorithms: ['HS256'] }, async (err, decoded: any) => {
      if (err || !decoded) {
        return res.status(401).json({ error: 'Unauthorized: Secure token validation failed.', errorKey: 'err_unauthorized_secure' });
      }

      const uid = String(decoded.userId || decoded.sub || '').trim();
      if (!uid) {
        return res.status(401).json({ error: 'Unauthorized: Secure token validation failed.', errorKey: 'err_unauthorized_secure' });
      }

      // Never trust role/sellerId claims alone — resolve tenant from DB.
      try {
        const dbUser = await prisma.sellerStaff.findUnique({
          where: { id: uid },
          select: {
            id: true,
            role: true,
            email: true,
            sellerId: true,
            isActive: true,
            status: true,
            phoneVerified: true,
            passwordHash: true,
            seller: { select: { dataLane: true, isActive: true } }
          }
        });
        if (!dbUser || !dbUser.isActive || dbUser.status === 'REMOVED' || dbUser.status === 'PERM_BANNED') {
          return res.status(401).json({ error: 'Unauthorized: Secure token validation failed.', errorKey: 'err_unauthorized_secure' });
        }
        if (dbUser.status === 'TEMP_BANNED') {
          return res.status(403).json({ error: 'Account temporarily banned.', errorKey: 'err_temp_banned' });
        }
        if (!dbUser.sellerId) {
          return res.status(403).json({ error: 'Seller organization required.', errorKey: 'err_tenant_required' });
        }

        const { passwordSessionStamp } = await import('./sessionCookies.js');
        if (!decoded.pwd || decoded.pwd !== passwordSessionStamp(String(dbUser.passwordHash || ''))) {
          return res.status(401).json({ error: 'Session expired. Sign in again.', errorKey: 'err_reauth_required' });
        }

        const knownRoles = new Set([
          'SUPER_ADMIN',
          'ADMIN',
          'WAREHOUSE_STAFF',
          'LOGISTICS_DRIVER',
          'SUPPORT_AGENT'
        ]);
        const userRole = knownRoles.has(String(dbUser.role)) ? String(dbUser.role) : 'SUPPORT_AGENT';

        if (!allowedRoles.includes(userRole)) {
          return res.status(403).json({ error: 'RBAC Access Denied.', errorKey: 'err_rbac_denied' });
        }

        const dataLane =
          String((dbUser as any).seller?.dataLane || decoded.dataLane || 'PUBLIC').toUpperCase() ===
          'TEST'
            ? 'TEST'
            : 'PUBLIC';

        req.user = {
          id: dbUser.id,
          role: userRole,
          email: dbUser.email || '',
          sellerId: dbUser.sellerId,
          phoneVerified: Boolean(dbUser.phoneVerified),
          dataLane
        } as any;
        (req as any).dataLane = dataLane;

        return next();
      } catch {
        return res.status(500).json({ error: 'Authorization failed.', errorKey: 'err_auth_failed' });
      }
    });
  };
};

export const debounceInput = (req: Request, res: Response, next: NextFunction) => {
  setTimeout(() => next(), 300);
};

export const authorizeApiKey = async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ error: 'API key required in Authorization header.', errorKey: 'err_api_key_required' });
    }

    const token = authHeader.split(' ')[1].trim();
    if (!token) {
      return res.status(401).json({ error: 'API key token is empty.', errorKey: 'err_api_key_empty' });
    }

    const crypto = await import('crypto');
    const hashed = `h$${crypto.createHash('sha256').update(token).digest('hex')}`;

    // Prefer hashed lookup; fall back to legacy plaintext rows.
    let apiKey = await prisma.apiKey.findUnique({ where: { key: hashed } });
    if (!apiKey) {
      apiKey = await prisma.apiKey.findUnique({ where: { key: token } });
    }

    if (!apiKey) {
      return res.status(401).json({ error: 'Invalid API key.', errorKey: 'err_invalid_api_key' });
    }

    req.user = {
      id: `api-key:${apiKey.id}`,
      role: 'API_CLIENT',
      email: 'integration@lanicenter.local',
      sellerId: apiKey.sellerId,
      apiKeyId: apiKey.id
    };

    next();
  } catch (error: any) {
    return res.status(500).json({ error: error?.message || 'Failed to authorize API key.' });
  }
};

export const maskSensitiveFields = (data: any, isManager: boolean) => {
  if (isManager) return data;
  if (!data) return data;

  const masked = { ...data };
  if (masked.phone) {
    masked.phone = masked.phone.replace(/(\+\d{5})\d+/, '$1••••');
  }
  return masked;
};

/** SUPER_ADMIN (owner) bypasses; SellerRole.fullAccess bypasses; else require key in DB. */
export const requirePermission = (permissionKey: string) => {
  return async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
    try {
      const user = req.user;
      if (!user?.id) {
        return res.status(401).json({ error: 'Authentication required.', errorKey: 'err_auth_required' });
      }

      if (user.role === 'SUPER_ADMIN') {
        return next();
      }

      if (String(user.id).startsWith('api-key:')) {
        return res.status(403).json({ error: 'Permission denied.', errorKey: 'err_permission_denied' });
      }

      const sellerId = user.sellerId || null;
      if (!sellerId) {
        return res.status(403).json({ error: 'Permission denied.', errorKey: 'err_permission_denied' });
      }

      const dbUser = await prisma.sellerStaff.findFirst({
        where: { id: user.id, sellerId },
        select: {
          sellerRole: { select: { fullAccess: true } }
        }
      });
      if (dbUser?.sellerRole?.fullAccess) {
        return next();
      }

      const granted = await prisma.sellerStaffPermission.findFirst({
        where: {
          sellerStaffId: user.id,
          permission: {
            key: permissionKey,
            sellerId
          }
        },
        select: { sellerStaffId: true }
      });

      if (!granted) {
        return res.status(403).json({ error: 'Permission denied.', errorKey: 'err_permission_denied' });
      }

      return next();
    } catch (err: any) {
      return res.status(500).json({ error: err?.message || 'Permission check failed.' });
    }
  };
};
