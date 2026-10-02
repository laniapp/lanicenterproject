import { Request, Response } from 'express';
import { prisma } from '../db.js';

export const clientIp = (req: Request) => {
  const xf = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
  return xf || req.socket?.remoteAddress || null;
};

export const writePlatformAudit = async (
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
    // never block
  }
};

export const requirePlatformOwner = (req: Request, res: Response): boolean => {
  const actor = (req as any).PlatformOperator;
  if (actor?.role !== 'OWNER') {
    res.status(403).json({
      error: 'Only platform OWNER can perform this action',
      errorKey: 'err_only_platform_owner_staff'
    });
    return false;
  }
  return true;
};

/** Permission keys: money.write, money.read, orders.write, buyers.write, catalog.write, settings.write */
export const platformHasPermission = (req: Request, key: string): boolean => {
  const actor = (req as any).PlatformOperator;
  if (!actor) return false;
  if (actor.role === 'OWNER') return true;
  const perms: string[] = Array.isArray(actor.permissions) ? actor.permissions : [];
  if (perms.includes('*') || perms.includes(key)) return true;
  // STAFF defaults: read-ish access for common ops
  if (actor.role === 'STAFF') {
    if (key.endsWith('.read')) return true;
    if (key === 'orders.write' || key === 'buyers.write' || key === 'catalog.write') return true;
  }
  return false;
};

export const requirePlatformPermission = (
  req: Request,
  res: Response,
  key: string
): boolean => {
  if (platformHasPermission(req, key)) return true;
  res.status(403).json({
    error: `Missing permission: ${key}`,
    errorKey: 'err_platform_permission'
  });
  return false;
};

/** Last settlement job heartbeat (in-memory). */
export let lastSettlementJobAt: Date | null = null;
export let lastSettlementJobResult: Record<string, number> | null = null;

export const recordSettlementJob = (result: { scanned: number; released: number; errors: number }) => {
  lastSettlementJobAt = new Date();
  lastSettlementJobResult = result;
};
