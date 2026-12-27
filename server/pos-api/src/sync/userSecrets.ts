/** POS user secrets must never leave the API as plaintext. */

const BCRYPT = /^\$2[aby]\$\d{2}\$/;

export function isBcryptHash(value: unknown): boolean {
  return typeof value === 'string' && BCRYPT.test(value);
}

function asRecord(raw: unknown): Record<string, unknown> {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    return { ...(raw as Record<string, unknown>) };
  }
  return {};
}

/**
 * Drop plaintext passwords from a sync payload or snapshot row.
 * Keep a bcrypt hash so another till can verify the same password.
 */
export function redactUserSecrets(
  raw: unknown,
): Record<string, unknown> {
  const out = asRecord(raw);
  const candidates = [out.password_hash, out.passwordHash, out.password];
  delete out.password;
  delete out.passwordHash;
  const hash = candidates.find((value) => isBcryptHash(value));
  if (typeof hash === 'string') {
    out.password_hash = hash;
  } else if (!isBcryptHash(out.password_hash)) {
    delete out.password_hash;
  }
  return out;
}

export function redactSyncPayload(
  entityType: string,
  raw: unknown,
): Record<string, unknown> {
  if (entityType !== 'users') return asRecord(raw);
  return redactUserSecrets(raw);
}
