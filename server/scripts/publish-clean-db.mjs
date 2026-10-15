/**
 * Destructive wipe of the Postgres DB behind DATABASE_URL, then migrate + seed lanes.
 *
 *   CONFIRM_WIPE=YES node scripts/publish-clean-db.mjs
 *
 * Optional: SKIP_DUMP=1 to skip the recommended pg_dump step.
 * Optional: SKIP_SEED=1 to wipe+migrate only (no seed-publish-lanes).
 */
import 'dotenv/config';
import { spawnSync } from 'child_process';
import { mkdirSync } from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

const url = String(process.env.DATABASE_URL || '').trim();
if (!url) {
  console.error('DATABASE_URL is not set.');
  process.exit(1);
}

if (process.env.CONFIRM_WIPE !== 'YES') {
  console.error('Refusing to wipe. Set CONFIRM_WIPE=YES to proceed.');
  console.error(`Target DATABASE_URL host: ${safeHost(url)}`);
  process.exit(1);
}

function safeHost(databaseUrl) {
  try {
    const u = new URL(databaseUrl);
    return `${u.hostname}:${u.port || '5432'}${u.pathname}`;
  } catch {
    return '(unparseable DATABASE_URL)';
  }
}

function run(cmd, args, opts = {}) {
  console.log(`\n> ${cmd} ${args.join(' ')}`);
  const r = spawnSync(cmd, args, {
    cwd: root,
    stdio: 'inherit',
    env: process.env,
    shell: false,
    ...opts
  });
  if (r.status !== 0) {
    console.error(`Command failed with exit ${r.status}`);
    process.exit(r.status || 1);
  }
}

console.log('=== publish-clean-db ===');
console.log(`DATABASE host: ${safeHost(url)}`);
console.log('This DROPS all data on that database.');

if (process.env.SKIP_DUMP !== '1') {
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const dumpPath = path.join(root, `backups`, `pre-wipe-${stamp}.sql`);
  console.log(`\nRecommended: pg_dump before wipe → ${dumpPath}`);
  console.log('(Set SKIP_DUMP=1 to silence this and skip dump.)');
  try {
    mkdirSync(path.dirname(dumpPath), { recursive: true });
    const dump = spawnSync('pg_dump', [url, '-f', dumpPath], {
      cwd: root,
      stdio: 'inherit',
      env: process.env
    });
    if (dump.status === 0) {
      console.log(`pg_dump ok: ${dumpPath}`);
    } else {
      console.warn('pg_dump failed or unavailable — continuing with wipe (CONFIRM_WIPE=YES).');
    }
  } catch (e) {
    console.warn(`pg_dump skipped: ${e?.message || e}`);
  }
}

// Full schema + data reset via Prisma migrations.
run('npx', ['prisma', 'migrate', 'reset', '--force', '--skip-seed']);

if (process.env.SKIP_SEED === '1') {
  console.log('\nSKIP_SEED=1 — done after migrate reset.');
  process.exit(0);
}

run('npx', ['tsx', 'scripts/seed-publish-lanes.mjs']);
console.log('\n=== wipe + seed complete ===');
