/**
 * Hire-ready worker lock (not an invitation).
 *
 * When a worker is hired later:
 * - Rand creates the Cursor account (Shankar does not need to).
 * - Only Rand and Shankar are Cursor admins / merge / deploy / office machine / support desk.
 * - Worker uses their own laptop, or a computer Rand hands them — stored on the employee record.
 * - Account may open exactly one area: buyer | supplier | admin | register (POS).
 * - Never: server, database, secrets, ops, deploy, or any other area.
 */

import {
  CURSOR_ADMIN_EMAILS,
  OPS_WORKER_AREAS,
  isOpsWorkerArea,
  normalizeOpsEmail,
  type OpsWorkerArea,
} from './opsPrincipals.js';

export type OpsWorkerDeviceChoice = 'own_laptop' | 'rand_handed';

export type OpsWorkerRecord = {
  /** Stable employee id (uuid when created). */
  id: string;
  email: string;
  displayName: string;
  /** Exactly one allowed product area. */
  area: OpsWorkerArea;
  device: OpsWorkerDeviceChoice;
  createdByEmail: string;
  createdAt: string;
  isActive: boolean;
};

export const workerSettingKey = (workerId: string) => `ops:worker:${workerId}`;

export const isCursorAdminEmail = (email: string | null | undefined): boolean => {
  const e = normalizeOpsEmail(email);
  return (CURSOR_ADMIN_EMAILS as readonly string[]).includes(e);
};

export const assertWorkerRecord = (input: {
  email: string;
  displayName: string;
  area: string;
  device: string;
  createdByEmail: string;
}): { ok: true; record: Omit<OpsWorkerRecord, 'id' | 'createdAt' | 'isActive'> } | { ok: false; error: string; errorKey: string } => {
  if (!isCursorAdminEmail(input.createdByEmail)) {
    return {
      ok: false,
      error: 'Only Rand or Shankar may create worker accounts',
      errorKey: 'err_ops_worker_admin_only',
    };
  }
  if (!isOpsWorkerArea(input.area)) {
    return {
      ok: false,
      error: `Worker area must be one of: ${OPS_WORKER_AREAS.join(', ')}`,
      errorKey: 'err_ops_worker_area',
    };
  }
  const device = String(input.device || '').trim() as OpsWorkerDeviceChoice;
  if (device !== 'own_laptop' && device !== 'rand_handed') {
    return {
      ok: false,
      error: 'Device must be own_laptop or rand_handed',
      errorKey: 'err_ops_worker_device',
    };
  }
  const email = normalizeOpsEmail(input.email);
  if (!email || !email.includes('@')) {
    return { ok: false, error: 'Worker email required', errorKey: 'err_email_required' };
  }
  if (isCursorAdminEmail(email)) {
    return {
      ok: false,
      error: 'Worker email cannot be an ops owner email',
      errorKey: 'err_ops_worker_not_owner',
    };
  }
  const name = String(input.displayName || '').trim();
  if (!name) {
    return { ok: false, error: 'Worker name required', errorKey: 'err_name_required' };
  }
  return {
    ok: true,
    record: {
      email,
      displayName: name,
      area: input.area as OpsWorkerArea,
      device,
      createdByEmail: normalizeOpsEmail(input.createdByEmail),
    },
  };
};

/** Forbidden surfaces for any worker — documented + enforced by area allowlist. */
export const OPS_WORKER_FORBIDDEN = [
  'server',
  'database',
  'secrets',
  'ops',
  'deploy',
  'platform',
  'support_desk_admin',
] as const;
