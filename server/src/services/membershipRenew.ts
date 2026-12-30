/** Plus and Pro both stay active until endsAt. A renew has to find either plan. */
export const RENEWABLE_MEMBERSHIP_PLANS = ['SHOP', 'PLUS', 'PRO'] as const;

export type MembershipPlan = 'SHOP' | 'PLUS' | 'PRO';

export function activePaidMembershipWhere(buyerId: string, now: Date) {
  return {
    buyerId,
    plan: { in: [...RENEWABLE_MEMBERSHIP_PLANS] },
    isActive: true,
    endsAt: { gte: now },
  };
}

/**
 * Add the purchased days onto the current end. A Pro row stays Pro unless
 * this purchase is itself Pro (Plus upgrades). Buying again must not start
 * the clock over from today.
 */
export function nextRenewedTerm(opts: {
  existingEndsAt: Date;
  existingPlan: string;
  plan: MembershipPlan;
  days: number;
  now: Date;
}): { endsAt: Date; plan: MembershipPlan } {
  const existingMs = opts.existingEndsAt.getTime();
  const nowMs = opts.now.getTime();
  const baseMs = existingMs > nowMs ? existingMs : nowMs;
  const endsAt = new Date(baseMs + opts.days * 86400_000);
  const current = opts.existingPlan.toUpperCase();
  const kept: MembershipPlan = current === 'PRO' ? 'PRO' : current === 'SHOP' ? 'SHOP' : 'PLUS';
  const rank = (plan: MembershipPlan): number => (plan === 'PRO' ? 3 : plan === 'PLUS' ? 2 : 1);
  return { endsAt, plan: rank(opts.plan) > rank(kept) ? opts.plan : kept };
}

export type MembershipClaim =
  | { ok: true; already: false }
  | { ok: true; already: true }
  | { ok: false; reason: string };

/**
 * The purchase-status poll and the provider webhook can both hear PAID
 * before either writes the row. Only the update that changed PENDING
 * activates the plan.
 */
export function resolveMembershipClaim(
  count: unknown,
  statusAfter: string | null | undefined
): MembershipClaim {
  if (Number(count) === 1) return { ok: true, already: false };
  if (String(statusAfter || '') === 'PAID') return { ok: true, already: true };
  return { ok: false, reason: `status_${statusAfter || 'unknown'}` };
}
