/**
 * Who may join as a marketplace supplier.
 * Retail shops (MWFRED_SELLER) cannot sign up; they may still buy retail on the buyer app.
 * Wholesalers / dividers list retail prices for shoppers and optional B2B tiers.
 */
export const SUPPLIER_SIGNUP_TYPES = ['JWMLA_SELLER', 'DIVIDER'] as const;
export type SupplierSignupType = (typeof SUPPLIER_SIGNUP_TYPES)[number];

/** All persisted Seller.businessType values (admin may still convert legacy retail). */
export const ALL_BUSINESS_TYPES = ['JWMLA_SELLER', 'MWFRED_SELLER', 'DIVIDER'] as const;
export type BusinessTypeId = (typeof ALL_BUSINESS_TYPES)[number];

export const DEFAULT_NEW_SELLER_TYPE: SupplierSignupType = 'JWMLA_SELLER';

export function isSupplierSignupType(raw: string): raw is SupplierSignupType {
  return (SUPPLIER_SIGNUP_TYPES as readonly string[]).includes(raw);
}

export function parseSupplierSignupType(
  raw: unknown,
  fallback: SupplierSignupType = DEFAULT_NEW_SELLER_TYPE
): SupplierSignupType {
  const v = String(raw || '').trim().toUpperCase();
  return isSupplierSignupType(v) ? v : fallback;
}

/** Admin create/update: allow all three; default new orgs to wholesaler. */
export function parseBusinessTypeForAdmin(
  raw: unknown,
  fallback: BusinessTypeId = DEFAULT_NEW_SELLER_TYPE
): BusinessTypeId {
  const v = String(raw || '').trim().toUpperCase();
  return (ALL_BUSINESS_TYPES as readonly string[]).includes(v)
    ? (v as BusinessTypeId)
    : fallback;
}
