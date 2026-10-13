-- Multi-tenant POS cloud: every shop row is scoped by seller_id.
-- Legacy/demo rows → platform_internal. Real suppliers use Seller.id from marketplace.
-- Global (no seller_id): schema_migrations, app_releases.

-- Tenant tables (must match TENANT_TABLES in scripts/check-seller-id-columns.mjs)
ALTER TABLE users ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE sync_changes ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE devices ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE device_commands ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE categories ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE suppliers ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE debt_transactions ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE sale_invoices ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE sale_invoice_items ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE purchase_invoices ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE purchase_invoice_items ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE return_invoices ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE return_invoice_items ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE expenditures ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE bank_accounts ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE bank_transactions ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE locations ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_balances ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_lots ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_reservations ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_transfers ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_adjustments ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE stock_counts ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE supplier_returns ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE deliveries ADD COLUMN IF NOT EXISTS seller_id TEXT;
ALTER TABLE counters ADD COLUMN IF NOT EXISTS seller_id TEXT;

UPDATE users SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE sync_changes SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE devices SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE device_commands SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE categories SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE products SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE suppliers SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE customers SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE debt_transactions SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE sale_invoices SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE sale_invoice_items SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE purchase_invoices SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE purchase_invoice_items SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE return_invoices SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE return_invoice_items SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE expenditures SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE bank_accounts SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE bank_transactions SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE locations SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_balances SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_movements SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_lots SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_reservations SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_transfers SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_adjustments SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE stock_counts SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE supplier_returns SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE deliveries SET seller_id = 'platform_internal' WHERE seller_id IS NULL;
UPDATE counters SET seller_id = 'platform_internal' WHERE seller_id IS NULL;

ALTER TABLE users ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE sync_changes ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE devices ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE device_commands ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE categories ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE products ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE suppliers ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE customers ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE debt_transactions ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE sale_invoices ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE sale_invoice_items ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE purchase_invoices ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE purchase_invoice_items ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE return_invoices ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE return_invoice_items ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE expenditures ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE bank_accounts ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE bank_transactions ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE locations ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_balances ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_movements ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_lots ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_reservations ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_transfers ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_adjustments ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE stock_counts ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE supplier_returns ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE deliveries ALTER COLUMN seller_id SET NOT NULL;
ALTER TABLE counters ALTER COLUMN seller_id SET NOT NULL;

-- Username unique per seller shop
ALTER TABLE users DROP CONSTRAINT IF EXISTS users_username_key;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_seller_username
  ON users (seller_id, username) WHERE deleted_at IS NULL;

DROP INDEX IF EXISTS idx_products_barcode;
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_seller_barcode
  ON products (seller_id, barcode)
  WHERE barcode IS NOT NULL AND deleted_at IS NULL;

-- stock_balances: include seller in PK
ALTER TABLE stock_balances DROP CONSTRAINT IF EXISTS stock_balances_pkey;
ALTER TABLE stock_balances ADD PRIMARY KEY (seller_id, product_id, location_id);

-- counters: include seller in PK
ALTER TABLE counters DROP CONSTRAINT IF EXISTS counters_pkey;
ALTER TABLE counters ADD PRIMARY KEY (seller_id, key);

CREATE INDEX IF NOT EXISTS idx_sync_changes_seller_seq ON sync_changes (seller_id, seq);
CREATE INDEX IF NOT EXISTS idx_devices_seller ON devices (seller_id);
CREATE INDEX IF NOT EXISTS idx_users_seller ON users (seller_id);
CREATE INDEX IF NOT EXISTS idx_products_seller ON products (seller_id);
