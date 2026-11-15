/**
 * Two sides of the same codebase.
 * public = homeserver database. work = Supabase (day-to-day and tests).
 * Production always stays on public, even if a copied env file says work.
 */
export type LaniSide = 'public' | 'work';

type EnvLike = Record<string, string | undefined>;

export function databaseHostname(raw: string): string {
  const value = String(raw || '').trim();
  if (!value) return '';
  try {
    return new URL(value).hostname.toLowerCase();
  } catch {
    return '';
  }
}

export function isSupabaseDatabaseUrl(raw: string): boolean {
  const host = databaseHostname(raw);
  return (
    host.endsWith('.supabase.co') ||
    host.endsWith('.supabase.com') ||
    host.includes('pooler.supabase.com')
  );
}

export function resolveLaniSide(env: EnvLike = process.env): LaniSide {
  const nodeEnv = String(env.NODE_ENV || '').trim().toLowerCase();
  if (nodeEnv === 'production' || nodeEnv === 'prod') return 'public';
  const raw = String(env.LANI_SIDE || '').trim().toLowerCase();
  if (raw === 'public' || raw === 'live') return 'public';
  if (raw === 'work' || raw === 'test') return 'work';
  return 'work';
}

export function resolveSideDatabaseUrl(side: LaniSide, env: EnvLike = process.env): string {
  if (side === 'work') {
    const url = String(env.DATABASE_URL_WORK || env.DATABASE_URL || '').trim();
    if (!url) throw new Error('Work side needs DATABASE_URL_WORK (Supabase).');
    if (!isSupabaseDatabaseUrl(url)) {
      throw new Error('Work side must use the Supabase database.');
    }
    return url;
  }

  const named = String(env.DATABASE_URL_PUBLIC || '').trim();
  const fallback = String(env.DATABASE_URL || '').trim();
  const url = named || (isSupabaseDatabaseUrl(fallback) ? '' : fallback);
  if (!url) throw new Error('Public side needs DATABASE_URL_PUBLIC (homeserver).');
  if (isSupabaseDatabaseUrl(url)) {
    throw new Error('Public side cannot use the Supabase database.');
  }
  return url;
}

/** A login code may be returned only to a loopback work process, never production. */
export function allowLocalOtpDebug(env: EnvLike, localDebug: boolean): boolean {
  if (resolveLaniSide(env) !== 'work') return false;
  return localDebug === true;
}

/** Point this process at one side. Does not print the database URL. */
export function applyLaniSide(env: EnvLike = process.env): LaniSide {
  const side = resolveLaniSide(env);
  env.LANI_SIDE = side;
  env.DATABASE_URL = resolveSideDatabaseUrl(side, env);
  return side;
}
