import type { Request } from 'express';
import { prisma } from '../db.js';

export type ForensicDevice = {
  ipAddress: string;
  userAgent?: string;
  deviceId?: string;
  deviceModel?: string;
  osVersion?: string;
};

export function deviceFromRequest(req: Request): ForensicDevice {
  const xf = String(req.headers['x-forwarded-for'] || '')
    .split(',')[0]
    .trim();
  const ip = xf || String(req.socket?.remoteAddress || req.ip || '').trim() || '0.0.0.0';
  const body = (req.body || {}) as Record<string, unknown>;
  return {
    ipAddress: ip.slice(0, 128),
    userAgent: String(req.headers['user-agent'] || '').slice(0, 512) || undefined,
    deviceId: String(body.deviceId || req.headers['x-device-id'] || '').trim().slice(0, 128) || undefined,
    deviceModel: String(body.deviceModel || req.headers['x-device-model'] || '').trim().slice(0, 128) || undefined,
    osVersion: String(body.osVersion || req.headers['x-os-version'] || '').trim().slice(0, 64) || undefined
  };
}

type ForensicAction =
  | 'SELLER_REGISTER'
  | 'KYC_SUBMIT'
  | 'KYC_DOC_UPLOAD'
  | 'TERMS_ACCEPT'
  | 'PRODUCT_CREATE'
  | 'PRODUCT_UPDATE'
  | 'PRODUCT_ARCHIVE'
  | 'KYC_APPROVE'
  | 'KYC_REJECT'
  | 'SELLER_SUSPEND';

export async function writeSellerForensic(opts: {
  sellerId: string;
  action: ForensicAction;
  req?: Request;
  device?: ForensicDevice;
  sellerStaffId?: string | null;
  operatorId?: string | null;
  entityType?: string | null;
  entityId?: string | null;
  termsVersion?: string | null;
  metadata?: Record<string, unknown> | null;
}): Promise<void> {
  const device = opts.device || (opts.req ? deviceFromRequest(opts.req) : { ipAddress: '0.0.0.0' });
  try {
    await prisma.sellerForensicEvent.create({
      data: {
        sellerId: opts.sellerId,
        sellerStaffId: opts.sellerStaffId || null,
        operatorId: opts.operatorId || null,
        action: opts.action as any,
        entityType: opts.entityType || null,
        entityId: opts.entityId || null,
        termsVersion: opts.termsVersion || null,
        ipAddress: device.ipAddress,
        userAgent: device.userAgent || null,
        deviceId: device.deviceId || null,
        deviceModel: device.deviceModel || null,
        osVersion: device.osVersion || null,
        metadata: (opts.metadata || undefined) as any
      }
    });
  } catch (err) {
    console.error('writeSellerForensic failed:', (err as Error)?.message || err);
  }
}

/** Block product mutations unless seller KYC is APPROVED and not suspended/archived. */
export async function assertSellerCanPublishProducts(sellerId: string): Promise<
  | { ok: true }
  | { ok: false; status: number; error: string; errorKey: string; verificationStatus?: string; rejectionReason?: string | null }
> {
  const seller = await prisma.seller.findUnique({
    where: { id: sellerId },
    select: {
      isActive: true,
      suspendedAt: true,
      archivedAt: true,
      verificationStatus: true,
      rejectionReason: true
    }
  });
  if (!seller) {
    return { ok: false, status: 404, error: 'Seller not found.', errorKey: 'err_seller_not_found' };
  }
  if (!seller.isActive || seller.archivedAt) {
    return {
      ok: false,
      status: 403,
      error: 'This seller account is closed.',
      errorKey: 'err_seller_archived',
      verificationStatus: seller.verificationStatus
    };
  }
  if (seller.suspendedAt || seller.verificationStatus === 'SUSPENDED') {
    return {
      ok: false,
      status: 403,
      error: 'Seller account is suspended.',
      errorKey: 'err_seller_suspended',
      verificationStatus: 'SUSPENDED',
      rejectionReason: seller.rejectionReason
    };
  }
  if (seller.verificationStatus !== 'APPROVED') {
    return {
      ok: false,
      status: 403,
      error: 'Complete KYC verification before publishing products.',
      errorKey: 'err_kyc_required',
      verificationStatus: seller.verificationStatus,
      rejectionReason: seller.rejectionReason
    };
  }
  return { ok: true };
}
