/**
 * Finish POS supplier access after password (+ MFA) validation.
 * Mints Nest JWTs via localhost seller-bootstrap.
 */
import type { Request, Response } from 'express';
import { ENV } from '../config/env.js';
import {
  assertSellerPosAllowed,
  isPosSuperAdminRole,
  POS_ENTITLEMENT_GRACE_DAYS,
} from './posEntitlement.js';
import { auditSecurity } from './sellerLoginPipeline.js';

export const issuePosAccessResponse = async (
  user: {
    id: string;
    role: string;
    sellerId: string | null;
    name?: string | null;
    email?: string | null;
    username?: string | null;
    phoneNumber?: string | null;
  },
  req: Request,
  res: Response
) => {
  if (!isPosSuperAdminRole(user.role)) {
    return res.status(403).json({
      error: 'Only supplier SUPER_ADMIN owners may open POS with marketplace credentials',
      errorKey: 'err_pos_owner_only',
    });
  }

  const gate = await assertSellerPosAllowed(user.sellerId);
  if (!gate.ok) {
    return res.status(gate.status).json({
      error: gate.error,
      errorKey: gate.errorKey,
    });
  }

  const username = String(user.username || user.email || user.phoneNumber || user.id)
    .trim()
    .toLowerCase();

  const bootstrapSecret = String(ENV.POS_BOOTSTRAP_SECRET || '').trim();
  const origin = ENV.POS_API_ORIGIN.replace(/\/$/, '');

  let nest: {
    accessToken?: string;
    refreshToken?: string;
    sellerId?: string;
    user?: Record<string, unknown>;
  };
  try {
    const r = await fetch(`${origin}/auth/seller-bootstrap`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Pos-Bootstrap-Secret': bootstrapSecret,
      },
      body: JSON.stringify({
        sellerId: gate.sellerId,
        staffId: user.id,
        username,
        name: user.name || username,
        phoneNumber: user.phoneNumber || null,
      }),
    });
    const body = (await r.json().catch(() => ({}))) as Record<string, unknown>;
    if (!r.ok) {
      return res.status(502).json({
        error:
          String(body.error || body.message || 'POS API bootstrap failed') ||
          'POS API bootstrap failed',
        errorKey: 'err_pos_bootstrap_failed',
      });
    }
    nest = body as typeof nest;
  } catch (err: any) {
    return res.status(502).json({
      error: err?.message || 'POS API unreachable',
      errorKey: 'err_pos_api_unreachable',
    });
  }

  await auditSecurity(user.id, 'pos.login.success', req, {
    sellerId: gate.sellerId,
  });

  return res.json({
    status: 'ok',
    posLogin: true,
    sellerId: gate.sellerId,
    graceDays: POS_ENTITLEMENT_GRACE_DAYS,
    entitlementExpiresAt: gate.entitlementExpiresAt,
    accessToken: nest.accessToken,
    refreshToken: nest.refreshToken,
    user: {
      ...(nest.user || {}),
      sellerStaffId: user.id,
      sellerId: gate.sellerId,
      name: user.name,
      email: user.email,
      role: 'admin',
    },
  });
};
