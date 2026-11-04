/**
 * Office ops door — any active platform operator (owner or staff)
 * may use the admin app and every /api/platform route.
 * Rand and Shankar stay the only emails that can hold the OWNER role.
 *
 * Dual-approval reactivation state is stored in Setting:
 *   key: ops:reactivate:{operatorId}
 *   value: JSON { deactivatedAt, deactivatedByEmail, approvals: [{ email, at }] }
 */

export const OPS_OWNER_EMAILS = [
  'rand.bahadinpsn@gmail.com',
  'shankarmardan2@gmail.com',
] as const;

/** Wipe+seed publish-lane OWNER accounts (PUBLIC / TEST isolation). */
export const PUBLISH_LANE_OPS_EMAILS = [
  'admin@lanicenter.com',
  'test-admin@lanicenter.com',
  'qa-admin-smoke@lanicenter.local',
] as const;

export type OpsOwnerEmail = (typeof OPS_OWNER_EMAILS)[number];

export const normalizeOpsEmail = (email: string | null | undefined): string =>
  String(email || '')
    .trim()
    .toLowerCase();

export const isOpsOwnerEmail = (email: string | null | undefined): boolean => {
  const e = normalizeOpsEmail(email);
  return (
    (OPS_OWNER_EMAILS as readonly string[]).includes(e) ||
    (PUBLISH_LANE_OPS_EMAILS as readonly string[]).includes(e)
  );
};

export type OpsSessionSubject = {
  email?: string | null;
  role?: string | null;
  isActive?: boolean | null;
};

/** Sign-in allowed for any active owner or staff operator. */
export const opsSessionAllowed = (user: OpsSessionSubject | null | undefined): boolean => {
  if (!user) return false;
  if (!user.isActive) return false;
  const role = String(user.role || '').toUpperCase();
  return role === 'OWNER' || role === 'STAFF';
};

export const OPS_DENIED = {
  error: 'This operator account cannot sign in',
  errorKey: 'err_ops_owner_only',
} as const;

export const OPS_REACTIVATE_PENDING = {
  error: 'Reactivation waiting for the other owner to approve',
  errorKey: 'err_ops_reactivate_pending',
  status: 'pending_approval' as const,
};

export type ReactivateApproval = { email: string; at: string };

export type ReactivatePending = {
  deactivatedAt: string;
  deactivatedByEmail: string;
  approvals: ReactivateApproval[];
};

export const reactivateSettingKey = (operatorId: string) => `ops:reactivate:${operatorId}`;

export const parseReactivatePending = (raw: string | null | undefined): ReactivatePending | null => {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw) as ReactivatePending;
    if (!parsed?.deactivatedAt || !Array.isArray(parsed.approvals)) return null;
    return {
      deactivatedAt: String(parsed.deactivatedAt),
      deactivatedByEmail: normalizeOpsEmail(parsed.deactivatedByEmail),
      approvals: parsed.approvals
        .map((a) => ({
          email: normalizeOpsEmail(a?.email),
          at: String(a?.at || ''),
        }))
        .filter((a) => a.email && a.at),
    };
  } catch {
    return null;
  }
};

/** True when both allowlisted owners have approved after the latest deactivate. */
export const bothOwnersApproved = (pending: ReactivatePending | null | undefined): boolean => {
  if (!pending) return false;
  const emails = new Set(pending.approvals.map((a) => a.email));
  return OPS_OWNER_EMAILS.every((e) => emails.has(e));
};

/**
 * Record one owner's approval for reactivating a turned-off ops owner.
 * Returns updated pending state (does not activate).
 */
export const recordReactivateApproval = (
  pending: ReactivatePending | null,
  approverEmail: string,
  opts?: { deactivatedByEmail?: string; deactivatedAt?: string }
): ReactivatePending => {
  const email = normalizeOpsEmail(approverEmail);
  const base: ReactivatePending = pending ?? {
    deactivatedAt: opts?.deactivatedAt || new Date().toISOString(),
    deactivatedByEmail: normalizeOpsEmail(opts?.deactivatedByEmail),
    approvals: [],
  };
  if (!isOpsOwnerEmail(email)) return base;
  if (base.approvals.some((a) => a.email === email)) return base;
  return {
    ...base,
    approvals: [...base.approvals, { email, at: new Date().toISOString() }],
  };
};

/** Areas a future worker account may open — never server/db/secrets/ops/deploy. */
export const OPS_WORKER_AREAS = ['buyer', 'supplier', 'admin', 'register'] as const;
export type OpsWorkerArea = (typeof OPS_WORKER_AREAS)[number];

export const isOpsWorkerArea = (area: string | null | undefined): area is OpsWorkerArea =>
  (OPS_WORKER_AREAS as readonly string[]).includes(String(area || '').trim().toLowerCase());

/** Cursor admins for the office — only Rand and Shankar. */
export const CURSOR_ADMIN_EMAILS = OPS_OWNER_EMAILS;
