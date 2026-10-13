/**
 * Lani POS supplier entitlement — platform-only gate.
 * Setting: seller:{sellerId}:posEnabled
 * Offline grace: POS_ENTITLEMENT_GRACE_DAYS (fixed product constant).
 */
import { prisma } from '../db.js';

/** Offline till may work this many days after last successful online entitlement check. */
export const POS_ENTITLEMENT_GRACE_DAYS = 7;

/** Reserved Nest tenant for legacy/demo POS cloud rows (not a real Seller). */
export const PLATFORM_INTERNAL_SELLER_ID = 'platform_internal';

export const posEnabledSettingKey = (sellerId: string) =>
  `seller:${String(sellerId || '').trim()}:posEnabled`;

export const isTruthySetting = (value: string | null | undefined): boolean =>
  String(value || '')
    .trim()
    .toLowerCase() === 'true';

export const readSellerPosEnabled = async (sellerId: string): Promise<boolean> => {
  const id = String(sellerId || '').trim();
  if (!id || id === PLATFORM_INTERNAL_SELLER_ID) return false;
  const row = await prisma.setting.findUnique({
    where: { key: posEnabledSettingKey(id) },
  });
  return isTruthySetting(row?.value);
};

export type PosEntitlementDenial = {
  ok: false;
  status: number;
  error: string;
  errorKey: string;
};

export type PosEntitlementOk = {
  ok: true;
  sellerId: string;
  graceDays: number;
  entitlementExpiresAt: string;
};

/**
 * Gate for POS access: org active + platform posEnabled.
 * Caller must still enforce SUPER_ADMIN on the staff user.
 */
export const assertSellerPosAllowed = async (
  sellerId: string | null | undefined
): Promise<PosEntitlementOk | PosEntitlementDenial> => {
  const id = String(sellerId || '').trim();
  if (!id) {
    return {
      ok: false,
      status: 403,
      error: 'No seller organization on this account',
      errorKey: 'err_pos_no_seller',
    };
  }
  if (id === PLATFORM_INTERNAL_SELLER_ID) {
    return {
      ok: false,
      status: 403,
      error: 'Internal POS tenant cannot use supplier POS login',
      errorKey: 'err_pos_internal_tenant',
    };
  }

  const seller = await prisma.seller.findUnique({
    where: { id },
    select: { id: true, isActive: true },
  });
  if (!seller) {
    return {
      ok: false,
      status: 404,
      error: 'Seller not found',
      errorKey: 'err_seller_not_found',
    };
  }
  if (!seller.isActive) {
    return {
      ok: false,
      status: 403,
      error: 'This organization is suspended',
      errorKey: 'err_org_suspended',
    };
  }

  const enabled = await readSellerPosEnabled(id);
  if (!enabled) {
    return {
      ok: false,
      status: 403,
      error: 'POS access is not enabled for this supplier',
      errorKey: 'err_pos_not_enabled',
    };
  }

  const expires = new Date(
    Date.now() + POS_ENTITLEMENT_GRACE_DAYS * 24 * 60 * 60 * 1000
  );
  return {
    ok: true,
    sellerId: id,
    graceDays: POS_ENTITLEMENT_GRACE_DAYS,
    entitlementExpiresAt: expires.toISOString(),
  };
};

export const isPosSuperAdminRole = (role: string | null | undefined): boolean =>
  String(role || '')
    .trim()
    .toUpperCase() === 'SUPER_ADMIN';
