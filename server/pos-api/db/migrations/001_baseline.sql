-- Lani Center POS API baseline schema (PostgreSQL).
-- Applied on boot by DatabaseService.runMigrations() from db/migrations/*.sql.
-- Column names are snake_case; Flutter camelCase payloads are normalized in SyncService.

CREATE TABLE IF NOT EXISTS schema_migrations (
  id TEXT PRIMARY KEY,
  applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'cashier',
  name TEXT,
  phone_number TEXT,
  id_number TEXT,
  is_hidden BOOLEAN NOT NULL DEFAULT FALSE,
  last_login TEXT,
  activity_log TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS sync_changes (
  seq BIGSERIAL PRIMARY KEY,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  operation TEXT NOT NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  device_id TEXT,
  row_version INTEGER DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sync_changes_seq ON sync_changes (seq);
CREATE INDEX IF NOT EXISTS idx_sync_changes_entity ON sync_changes (entity_type, entity_id);

CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  name TEXT,
  platform TEXT,
  app_version TEXT,
  label TEXT,
  pending_outbox INTEGER NOT NULL DEFAULT 0,
  last_error TEXT,
  sync_cursor BIGINT NOT NULL DEFAULT 0,
  last_seen_at TIMESTAMPTZ,
  last_sync_at TIMESTAMPTZ,
  status TEXT NOT NULL DEFAULT 'active',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS device_commands (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
  command TEXT NOT NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_by TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  result TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  acked_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_device_commands_pending
  ON device_commands (device_id, status, created_at);

CREATE TABLE IF NOT EXISTS app_releases (
  id TEXT PRIMARY KEY,
  version TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT 'all',
  title TEXT,
  notes TEXT,
  download_url TEXT,
  force_update BOOLEAN NOT NULL DEFAULT FALSE,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY,
  name TEXT,
  icon_code_point INTEGER,
  color_value INTEGER,
  description TEXT,
  order_index INTEGER DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS products (
  id TEXT PRIMARY KEY,
  barcode TEXT,
  name TEXT,
  category_id TEXT,
  category_name TEXT,
  summary TEXT,
  size TEXT,
  stock DOUBLE PRECISION DEFAULT 0,
  current_wac DOUBLE PRECISION DEFAULT 0,
  price DOUBLE PRECISION DEFAULT 0,
  wholesale_price DOUBLE PRECISION DEFAULT 0,
  wholesaler_price DOUBLE PRECISION DEFAULT 0,
  image_path TEXT,
  images_json TEXT,
  low_stock_threshold INTEGER DEFAULT 5,
  units_per_pack INTEGER DEFAULT 1,
  track_lots BOOLEAN DEFAULT FALSE,
  reorder_point INTEGER,
  reorder_qty INTEGER,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode
  ON products (barcode) WHERE barcode IS NOT NULL AND deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS suppliers (
  id TEXT PRIMARY KEY,
  name TEXT,
  phone TEXT,
  address TEXT,
  email TEXT,
  notes TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS customers (
  id TEXT PRIMARY KEY,
  name TEXT,
  phone TEXT,
  address TEXT,
  total_debt DOUBLE PRECISION DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS debt_transactions (
  id TEXT PRIMARY KEY,
  customer_id TEXT,
  description TEXT,
  amount DOUBLE PRECISION,
  amount_iqd DOUBLE PRECISION,
  amount_usd DOUBLE PRECISION,
  exchange_rate DOUBLE PRECISION,
  type TEXT,
  date TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS sale_invoices (
  id TEXT PRIMARY KEY,
  customer_id TEXT,
  customer_name TEXT,
  payment_method TEXT,
  total_amount DOUBLE PRECISION,
  total_amount_usd DOUBLE PRECISION DEFAULT 0,
  total_amount_iqd DOUBLE PRECISION DEFAULT 0,
  discount DOUBLE PRECISION DEFAULT 0,
  discount_usd DOUBLE PRECISION DEFAULT 0,
  discount_iqd DOUBLE PRECISION DEFAULT 0,
  amount_paid DOUBLE PRECISION,
  amount_paid_usd DOUBLE PRECISION DEFAULT 0,
  amount_paid_iqd DOUBLE PRECISION DEFAULT 0,
  change_due DOUBLE PRECISION,
  change_due_usd DOUBLE PRECISION DEFAULT 0,
  change_due_iqd DOUBLE PRECISION DEFAULT 0,
  date TEXT,
  user_id TEXT,
  status TEXT,
  accountant_notes TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS sale_invoice_items (
  id TEXT PRIMARY KEY,
  invoice_id TEXT,
  product_id TEXT,
  product_name TEXT,
  quantity DOUBLE PRECISION,
  purchase_price DOUBLE PRECISION,
  purchase_price_usd DOUBLE PRECISION DEFAULT 0,
  purchase_price_iqd DOUBLE PRECISION DEFAULT 0,
  sale_price DOUBLE PRECISION,
  sale_price_usd DOUBLE PRECISION DEFAULT 0,
  sale_price_iqd DOUBLE PRECISION DEFAULT 0,
  wac_at_sale DOUBLE PRECISION DEFAULT 0,
  selected_image_path TEXT,
  selected_color TEXT,
  note TEXT,
  remote_id TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS purchase_invoices (
  id TEXT PRIMARY KEY,
  invoice_number TEXT,
  company_name TEXT,
  supplier_id TEXT,
  supplier_name TEXT,
  date TEXT,
  user_id TEXT,
  status TEXT,
  accountant_notes TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS purchase_invoice_items (
  id TEXT PRIMARY KEY,
  invoice_id TEXT,
  product_id TEXT,
  product_name TEXT,
  quantity DOUBLE PRECISION,
  purchase_price DOUBLE PRECISION,
  sale_price DOUBLE PRECISION,
  note TEXT,
  purchase_price_usd DOUBLE PRECISION DEFAULT 0,
  purchase_price_iqd DOUBLE PRECISION DEFAULT 0,
  sale_price_usd DOUBLE PRECISION DEFAULT 0,
  sale_price_iqd DOUBLE PRECISION DEFAULT 0,
  wac_at_sale DOUBLE PRECISION DEFAULT 0,
  remote_id TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS return_invoices (
  id TEXT PRIMARY KEY,
  return_invoice_number TEXT,
  original_sale_invoice_id TEXT,
  date TEXT,
  user_id TEXT,
  reason TEXT,
  status TEXT,
  accountant_notes TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS return_invoice_items (
  id TEXT PRIMARY KEY,
  return_invoice_id TEXT,
  product_id TEXT,
  product_name TEXT,
  quantity DOUBLE PRECISION,
  purchase_price DOUBLE PRECISION,
  purchase_price_usd DOUBLE PRECISION DEFAULT 0,
  purchase_price_iqd DOUBLE PRECISION DEFAULT 0,
  sale_price DOUBLE PRECISION,
  sale_price_usd DOUBLE PRECISION DEFAULT 0,
  sale_price_iqd DOUBLE PRECISION DEFAULT 0,
  note TEXT,
  wac_at_sale DOUBLE PRECISION DEFAULT 0,
  remote_id TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS expenditures (
  id TEXT PRIMARY KEY,
  date TEXT,
  amount DOUBLE PRECISION,
  currency TEXT,
  category TEXT,
  vendor TEXT,
  note TEXT,
  is_deleted BOOLEAN DEFAULT FALSE,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS bank_accounts (
  id TEXT PRIMARY KEY,
  name TEXT,
  balance DOUBLE PRECISION DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS bank_transactions (
  id TEXT PRIMARY KEY,
  account_id TEXT,
  date TEXT,
  amount DOUBLE PRECISION,
  type TEXT,
  note TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS locations (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  code TEXT NOT NULL,
  type TEXT NOT NULL,
  is_sellable BOOLEAN DEFAULT TRUE,
  is_active BOOLEAN DEFAULT TRUE,
  is_default_sale BOOLEAN DEFAULT FALSE,
  sort_order INTEGER DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS stock_balances (
  product_id TEXT NOT NULL,
  location_id TEXT NOT NULL,
  qty DOUBLE PRECISION DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  PRIMARY KEY (product_id, location_id)
);

CREATE TABLE IF NOT EXISTS stock_movements (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL,
  location_id TEXT NOT NULL,
  to_location_id TEXT,
  lot_id TEXT,
  qty DOUBLE PRECISION NOT NULL,
  type TEXT NOT NULL,
  ref_type TEXT,
  ref_id TEXT,
  user_id TEXT,
  note TEXT,
  created_at TEXT NOT NULL,
  unit_cost DOUBLE PRECISION DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_stock_movements_product
  ON stock_movements (product_id, created_at);

CREATE TABLE IF NOT EXISTS stock_lots (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL,
  location_id TEXT NOT NULL,
  lot_code TEXT NOT NULL,
  expiry_date TEXT,
  qty DOUBLE PRECISION DEFAULT 0,
  unit_cost DOUBLE PRECISION DEFAULT 0,
  created_at TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS stock_reservations (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL,
  qty DOUBLE PRECISION NOT NULL,
  customer_id TEXT,
  note TEXT,
  status TEXT NOT NULL,
  user_id TEXT,
  created_at TEXT,
  expires_at TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS stock_transfers (
  id TEXT PRIMARY KEY,
  from_location_id TEXT NOT NULL,
  to_location_id TEXT NOT NULL,
  status TEXT NOT NULL,
  user_id TEXT,
  created_at TEXT,
  posted_at TEXT,
  note TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS stock_adjustments (
  id TEXT PRIMARY KEY,
  location_id TEXT NOT NULL,
  reason TEXT NOT NULL,
  status TEXT NOT NULL,
  user_id TEXT,
  note TEXT,
  photo_path TEXT,
  created_at TEXT,
  posted_at TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS stock_counts (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  period_type TEXT NOT NULL,
  period_key TEXT,
  scope TEXT NOT NULL,
  category_name TEXT,
  location_id TEXT,
  abc_class TEXT,
  target_percent INTEGER,
  blind BOOLEAN DEFAULT FALSE,
  freeze_sales BOOLEAN DEFAULT FALSE,
  status TEXT NOT NULL,
  freeze_snapshot_at TEXT,
  created_by TEXT,
  counted_by_users TEXT,
  approved_by TEXT,
  second_approver_id TEXT,
  created_at TEXT,
  posted_at TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS supplier_returns (
  id TEXT PRIMARY KEY,
  supplier_id TEXT,
  supplier_name TEXT,
  location_id TEXT NOT NULL,
  status TEXT NOT NULL,
  user_id TEXT,
  note TEXT,
  purchase_invoice_id TEXT,
  created_at TEXT,
  posted_at TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS deliveries (
  id TEXT PRIMARY KEY,
  customer_name TEXT,
  address TEXT,
  phone TEXT,
  status TEXT,
  delivered_date TEXT,
  items_json TEXT,
  delivery_fee DOUBLE PRECISION DEFAULT 0,
  subtotal DOUBLE PRECISION DEFAULT 0,
  discount DOUBLE PRECISION DEFAULT 0,
  total DOUBLE PRECISION DEFAULT 0,
  sale_invoice_id TEXT,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS counters (
  key TEXT PRIMARY KEY,
  value BIGINT NOT NULL DEFAULT 0,
  device_id TEXT,
  row_version INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- Default inventory locations (same IDs as Flutter InventorySchema).
INSERT INTO locations (id, name, code, type, is_sellable, is_active, is_default_sale, sort_order)
VALUES
  ('loc_main_store', 'Main Store', 'MAIN', 'store', TRUE, TRUE, TRUE, 0),
  ('loc_warehouse', 'Warehouse', 'WH', 'warehouse', TRUE, TRUE, FALSE, 1),
  ('loc_quarantine', 'Damaged / Quarantine', 'QUAR', 'quarantine', FALSE, TRUE, FALSE, 2)
ON CONFLICT (id) DO NOTHING;
