#!/usr/bin/env node
/**
 * Miss-proof check: TENANT_TABLES registry + optional live information_schema.
 * Usage: node scripts/check-seller-id-columns.mjs
 */
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';
import { createRequire } from 'module';

const __dirname = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);

const TENANT_TABLES = [
  'users',
  'sync_changes',
  'devices',
  'device_commands',
  'categories',
  'products',
  'suppliers',
  'customers',
  'debt_transactions',
  'sale_invoices',
  'sale_invoice_items',
  'purchase_invoices',
  'purchase_invoice_items',
  'return_invoices',
  'return_invoice_items',
  'expenditures',
  'bank_accounts',
  'bank_transactions',
  'locations',
  'stock_balances',
  'stock_movements',
  'stock_lots',
  'stock_reservations',
  'stock_transfers',
  'stock_adjustments',
  'stock_counts',
  'supplier_returns',
  'deliveries',
  'counters',
];

const GLOBAL_ALLOWLIST = new Set(['schema_migrations', 'app_releases']);

function buildUrl() {
  if (process.env.DATABASE_URL) return process.env.DATABASE_URL;
  const user = process.env.POSTGRES_USER || 'lani_pos';
  const password = process.env.POSTGRES_PASSWORD || 'lani_secret';
  const db = process.env.POSTGRES_DB || 'lani_center_pos';
  const host = process.env.POSTGRES_HOST || '127.0.0.1';
  const port = process.env.POSTGRES_PORT || '5432';
  return `postgresql://${encodeURIComponent(user)}:${encodeURIComponent(password)}@${host}:${port}/${db}`;
}

async function main() {
  const constPath = join(__dirname, '../src/common/tenant.constants.ts');
  const constSrc = readFileSync(constPath, 'utf8');
  for (const t of TENANT_TABLES) {
    if (!constSrc.includes(`'${t}'`)) {
      console.error(`tenant.constants.ts missing table ${t}`);
      process.exit(1);
    }
  }

  const migPath = join(__dirname, '../db/migrations/002_seller_tenancy.sql');
  const mig = readFileSync(migPath, 'utf8');
  for (const t of TENANT_TABLES) {
    if (!mig.includes(`ALTER TABLE ${t} ADD COLUMN IF NOT EXISTS seller_id`)) {
      console.error(`002_seller_tenancy.sql missing ALTER for ${t}`);
      process.exit(1);
    }
  }

  console.log(
    'Static seller_id registry OK (%d tenant tables; globals: %s)',
    TENANT_TABLES.length,
    [...GLOBAL_ALLOWLIST].join(', '),
  );

  let pg;
  try {
    pg = require('pg');
  } catch {
    console.log('pg not installed — skipping live DB check');
    return;
  }

  const client = new pg.Client({ connectionString: buildUrl() });
  try {
    await client.connect();
  } catch (err) {
    console.warn('DB unreachable — skipping live check:', err.message);
    return;
  }

  try {
    const { rows: tables } = await client.query(`
      SELECT table_name
      FROM information_schema.tables
      WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
    `);
    const names = tables.map((r) => r.table_name);
    const missingSellerId = [];
    for (const name of names) {
      if (GLOBAL_ALLOWLIST.has(name)) continue;
      const { rows: cols } = await client.query(
        `
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = $1 AND column_name = 'seller_id'
        `,
        [name],
      );
      if (!cols.length) missingSellerId.push(name);
    }
    if (missingSellerId.length) {
      console.error(
        'Tables missing seller_id:',
        missingSellerId.join(', '),
      );
      process.exit(1);
    }
    console.log('Live seller_id check OK — %d public tables', names.length);
  } finally {
    await client.end();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
