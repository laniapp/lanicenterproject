/** Buyer plan ids from the catalog, and the membership row they grant. */

export type PaidMembershipPlan = 'SHOP' | 'PLUS' | 'PRO';

const PAID_PLANS: readonly PaidMembershipPlan[] = ['SHOP', 'PLUS', 'PRO'];

export function paidMembershipPlans(): PaidMembershipPlan[] {
  return [...PAID_PLANS];
}

/**
 * shop_* is the cheap plan (shipping, no extra AI).
 * home_* and legacy plus_* are Home (Plus AI and photo search).
 * care_* and legacy pro_* are Care.
 */
export function membershipTierForPlanId(planId: string): PaidMembershipPlan {
  const family = String(planId || '').trim().toLowerCase().split('_')[0] || '';
  if (family === 'care' || family === 'pro') return 'PRO';
  if (family === 'shop') return 'SHOP';
  return 'PLUS';
}

/** Keep the higher plan when a renewal lands on an active membership. */
export function higherMembershipPlan(current: string, incoming: PaidMembershipPlan): PaidMembershipPlan {
  const rank = (plan: string): number => {
    if (plan === 'PRO') return 3;
    if (plan === 'PLUS') return 2;
    if (plan === 'SHOP') return 1;
    return 0;
  };
  const kept = String(current || '').toUpperCase();
  if (rank(incoming) > rank(kept)) return incoming;
  if (kept === 'PRO' || kept === 'PLUS' || kept === 'SHOP') return kept;
  return incoming;
}

export function storedMembershipPlan(plan: string | null | undefined): PaidMembershipPlan | null {
  const p = String(plan || '').toUpperCase();
  if (p === 'PRO' || p === 'PLUS' || p === 'SHOP') return p;
  return null;
}

/** Shop pays for shipping, not for the Home or Care AI allowance. */
export function aiAllowance(plan: string | null | undefined): 'free' | 'plus' | 'pro' {
  const stored = storedMembershipPlan(plan);
  if (stored === 'PRO') return 'pro';
  if (stored === 'PLUS') return 'plus';
  return 'free';
}

export function photoSearchAllowed(plan: string | null | undefined): boolean {
  const stored = storedMembershipPlan(plan);
  return stored === 'PLUS' || stored === 'PRO';
}
