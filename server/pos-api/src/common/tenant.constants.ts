/** Reserved Nest tenant for legacy/demo POS cloud rows (not a marketplace Seller). */
export const PLATFORM_INTERNAL_SELLER_ID = 'platform_internal';

/**
 * Every Postgres base table that MUST have seller_id.
 * Keep in sync with db/migrations/002_seller_tenancy.sql
 * and scripts/check-seller-id-columns.mjs
 */
export const TENANT_TABLES = [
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
] as const;

/** Global tables that must NOT require seller_id. */
export const GLOBAL_TABLES = ['schema_migrations', 'app_releases'] as const;

export const ENTITY_TABLE: Record<string, string> = {
  users: 'users',
  categories: 'categories',
  products: 'products',
  suppliers: 'suppliers',
  customers: 'customers',
  debt_transactions: 'debt_transactions',
  sale_invoices: 'sale_invoices',
  sale_invoice_items: 'sale_invoice_items',
  purchase_invoices: 'purchase_invoices',
  purchase_invoice_items: 'purchase_invoice_items',
  return_invoices: 'return_invoices',
  return_invoice_items: 'return_invoice_items',
  expenditures: 'expenditures',
  bank_accounts: 'bank_accounts',
  bank_transactions: 'bank_transactions',
  locations: 'locations',
  stock_balances: 'stock_balances',
  stock_movements: 'stock_movements',
  stock_lots: 'stock_lots',
  stock_reservations: 'stock_reservations',
  stock_transfers: 'stock_transfers',
  stock_adjustments: 'stock_adjustments',
  stock_counts: 'stock_counts',
  supplier_returns: 'supplier_returns',
  deliveries: 'deliveries',
  counters: 'counters',
};
