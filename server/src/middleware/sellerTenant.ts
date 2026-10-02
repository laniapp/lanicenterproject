import type { Request, Response, NextFunction } from 'express';

/**
 * Seller-panel tenant isolation.
 * Every seller staff request must be bound to exactly one organization (sellerId).
 * Client-supplied sellerId / organizationId must never select another tenant.
 */

export function getTenantSellerId(req: Request): string | null {
  const id = String((req as any).user?.sellerId || '').trim();
  return id || null;
}

/** Fail closed: no sellerId ⇒ no data. */
export function requireTenantSellerId(req: Request): string {
  const id = getTenantSellerId(req);
  if (!id) {
    const err: any = new Error('Seller organization required.');
    err.status = 403;
    err.errorKey = 'err_tenant_required';
    throw err;
  }
  return id;
}

/** Soft write-lock: unverified phone cannot sell / mutate catalog. */
export function requirePhoneVerified(req: Request, res: Response, next: NextFunction) {
  const verified = Boolean((req as any).user?.phoneVerified);
  if (verified) return next();
  return res.status(403).json({
    error: 'Verify your phone number in Account settings before making changes.',
    errorKey: 'err_phone_verify_required'
  });
}

/**
 * Drop client attempts to switch tenant via query/body.
 * Auth-derived req.user.sellerId is the only source of truth.
 */
export function stripClientTenantOverrides(req: Request, _res: Response, next: NextFunction) {
  try {
    if (req.query && typeof req.query === 'object') {
      delete (req.query as any).sellerId;
      delete (req.query as any).organizationId;
      delete (req.query as any).orgId;
    }
    if (req.body && typeof req.body === 'object' && !Array.isArray(req.body)) {
      delete (req.body as any).sellerId;
      delete (req.body as any).organizationId;
      delete (req.body as any).orgId;
    }
  } catch {
    /* ignore */
  }
  next();
}

/** After auth: require tenant binding on seller panel APIs. */
export function requireSellerTenant(req: Request, res: Response, next: NextFunction) {
  const id = getTenantSellerId(req);
  if (!id) {
    return res.status(403).json({
      error: 'Seller organization required.',
      errorKey: 'err_tenant_required'
    });
  }
  (req as any).tenantSellerId = id;
  return next();
}
