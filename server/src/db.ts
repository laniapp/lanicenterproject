import { PrismaClient } from '@prisma/client';
import './config/env.js';

/**
 * Neon pooler closes idle TCP sockets. A large Prisma pool then floods
 * `prisma:error … kind: Closed`. Use 1 connection + keepalive + quiet retry.
 */
function neonAwareDatabaseUrl(raw: string): string {
  if (!raw) return raw;
  try {
    const url = new URL(raw);
    const isPooler = url.hostname.includes('-pooler') || url.searchParams.get('pgbouncer') === 'true';

    if (isPooler) {
      url.searchParams.set('pgbouncer', 'true');
      // One socket: fewer idle drops, less Closed spam under nodemon.
      url.searchParams.set('connection_limit', '1');
      // Prepared statements break with PgBouncer transaction pooling.
      if (!url.searchParams.has('statement_cache_size')) {
        url.searchParams.set('statement_cache_size', '0');
      }
    } else if (!url.searchParams.has('connection_limit')) {
      url.searchParams.set('connection_limit', '3');
    }

    if (!url.searchParams.has('connect_timeout')) {
      url.searchParams.set('connect_timeout', '30');
    }
    if (!url.searchParams.has('pool_timeout')) {
      url.searchParams.set('pool_timeout', '30');
    }

    // channel_binding can flake through some poolers
    if (url.searchParams.get('channel_binding') === 'require') {
      url.searchParams.set('channel_binding', 'prefer');
    }

    return url.toString();
  } catch {
    return raw;
  }
}

const globalForPrisma = globalThis as unknown as {
  __laniPrisma?: PrismaClient;
  __laniPrismaRetryHooked?: boolean;
  __laniPrismaKeepalive?: ReturnType<typeof setInterval>;
};

const datasourceUrl = neonAwareDatabaseUrl(process.env.DATABASE_URL || '');

export const prisma =
  globalForPrisma.__laniPrisma ||
  new PrismaClient({
    datasources: datasourceUrl ? { db: { url: datasourceUrl } } : undefined,
    // Engine still prints some Closed lines; keep app logs quiet.
    log: process.env.NODE_ENV === 'development' ? ['warn'] : ['error']
  });

const isTransientDbError = (err: unknown) => {
  const anyErr = err as { code?: string; message?: string };
  const msg = String(anyErr?.message || err || '');
  return (
    anyErr?.code === 'P1017' ||
    anyErr?.code === 'P1001' ||
    anyErr?.code === 'P1002' ||
    anyErr?.code === 'P1008' ||
    /kind:\s*Closed/i.test(msg) ||
    /Server has closed the connection/i.test(msg) ||
    /Can't reach database server/i.test(msg) ||
    /Connection reset/i.test(msg) ||
    /ECONNRESET/i.test(msg)
  );
};

if (!globalForPrisma.__laniPrismaRetryHooked) {
  // Soft retry only — full disconnect/reconnect thrashes the pool and multiplies Closed errors.
  prisma.$use(async (params, next) => {
    try {
      return await next(params);
    } catch (err) {
      if (!isTransientDbError(err)) throw err;
      return next(params);
    }
  });
  globalForPrisma.__laniPrismaRetryHooked = true;
}

// Keep the single pooled socket warm so Neon is less likely to idle-close it.
if (!globalForPrisma.__laniPrismaKeepalive) {
  globalForPrisma.__laniPrismaKeepalive = setInterval(() => {
    prisma.$queryRaw`SELECT 1`.catch(() => {
      /* next real query will soft-retry */
    });
  }, 45_000);
  // Don't keep the process alive solely for the timer in tests/scripts.
  globalForPrisma.__laniPrismaKeepalive.unref?.();
}

if (process.env.NODE_ENV !== 'production') {
  globalForPrisma.__laniPrisma = prisma;
}

process.once('beforeExit', async () => {
  if (globalForPrisma.__laniPrismaKeepalive) {
    clearInterval(globalForPrisma.__laniPrismaKeepalive);
    globalForPrisma.__laniPrismaKeepalive = undefined;
  }
  try {
    await prisma.$disconnect();
  } catch {
    /* ignore */
  }
});
