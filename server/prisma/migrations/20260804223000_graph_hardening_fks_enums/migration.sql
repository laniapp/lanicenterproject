-- Ensure money/notif/thread tables exist (were historically applied via db push).
CREATE TABLE IF NOT EXISTS "wallet_ledger_entries" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "provider" TEXT NOT NULL,
    "direction" TEXT NOT NULL,
    "amountIqd" DECIMAL(15,2) NOT NULL,
    "orderId" TEXT,
    "note" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "wallet_ledger_entries_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "wallet_ledger_entries_sellerId_createdAt_idx" ON "wallet_ledger_entries"("sellerId", "createdAt");

CREATE TABLE IF NOT EXISTS "order_settlements" (
    "id" TEXT NOT NULL,
    "orderId" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "grossIqd" DECIMAL(15,2) NOT NULL,
    "feePercentSnapshot" DECIMAL(5,2) NOT NULL,
    "feeIqd" DECIMAL(15,2) NOT NULL,
    "netSellerIqd" DECIMAL(15,2) NOT NULL,
    "paymentMethod" TEXT,
    "status" TEXT NOT NULL DEFAULT 'HELD',
    "capturedAt" TIMESTAMP(3),
    "releasableAt" TIMESTAMP(3),
    "releasedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "order_settlements_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "order_settlements_orderId_key" ON "order_settlements"("orderId");
CREATE INDEX IF NOT EXISTS "order_settlements_sellerId_status_idx" ON "order_settlements"("sellerId", "status");
CREATE INDEX IF NOT EXISTS "order_settlements_status_releasableAt_idx" ON "order_settlements"("status", "releasableAt");

CREATE TABLE IF NOT EXISTS "platform_ledger_entries" (
    "id" TEXT NOT NULL,
    "accountType" TEXT NOT NULL,
    "entryType" TEXT NOT NULL,
    "sellerId" TEXT,
    "orderId" TEXT,
    "paymentMethod" TEXT,
    "grossIqd" DECIMAL(15,2) NOT NULL,
    "feeIqd" DECIMAL(15,2) NOT NULL DEFAULT 0,
    "netIqd" DECIMAL(15,2) NOT NULL,
    "idempotencyKey" TEXT NOT NULL,
    "meta" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "platform_ledger_entries_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "platform_ledger_entries_idempotencyKey_key" ON "platform_ledger_entries"("idempotencyKey");
CREATE INDEX IF NOT EXISTS "platform_ledger_entries_sellerId_createdAt_idx" ON "platform_ledger_entries"("sellerId", "createdAt");
CREATE INDEX IF NOT EXISTS "platform_ledger_entries_orderId_idx" ON "platform_ledger_entries"("orderId");
CREATE INDEX IF NOT EXISTS "platform_ledger_entries_accountType_createdAt_idx" ON "platform_ledger_entries"("accountType", "createdAt");

CREATE TABLE IF NOT EXISTS "payout_requests" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "amountIqd" DECIMAL(15,2) NOT NULL,
    "provider" TEXT NOT NULL DEFAULT 'manual',
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "staffNote" TEXT,
    "createdBy" TEXT,
    "externalRef" TEXT,
    "paidAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "payout_requests_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "payout_requests_sellerId_status_idx" ON "payout_requests"("sellerId", "status");

CREATE TABLE IF NOT EXISTS "seller_notifications" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "staffId" TEXT,
    "type" TEXT NOT NULL,
    "title" TEXT NOT NULL,
    "body" TEXT NOT NULL,
    "payload" JSONB,
    "readAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "seller_notifications_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "seller_notifications_sellerId_createdAt_idx" ON "seller_notifications"("sellerId", "createdAt");
CREATE INDEX IF NOT EXISTS "seller_notifications_staffId_readAt_idx" ON "seller_notifications"("staffId", "readAt");

CREATE TABLE IF NOT EXISTS "order_threads" (
    "id" TEXT NOT NULL,
    "orderId" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "buyerId" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "order_threads_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "order_threads_orderId_key" ON "order_threads"("orderId");
CREATE INDEX IF NOT EXISTS "order_threads_sellerId_updatedAt_idx" ON "order_threads"("sellerId", "updatedAt");

CREATE TABLE IF NOT EXISTS "order_messages" (
    "id" TEXT NOT NULL,
    "threadId" TEXT NOT NULL,
    "senderType" TEXT NOT NULL,
    "senderId" TEXT NOT NULL,
    "body" VARCHAR(2000) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "readAtBuyer" TIMESTAMP(3),
    "readAtSeller" TIMESTAMP(3),
    CONSTRAINT "order_messages_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "order_messages_threadId_createdAt_idx" ON "order_messages"("threadId", "createdAt");

CREATE TABLE IF NOT EXISTS "product_insight_events" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "productId" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "buyerId" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "product_insight_events_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "product_insight_events_sellerId_createdAt_idx" ON "product_insight_events"("sellerId", "createdAt");
CREATE INDEX IF NOT EXISTS "product_insight_events_productId_type_idx" ON "product_insight_events"("productId", "type");

-- Graph hardening: FKs + settlement/payout enums.
-- Safe for live DB (cast status) and idempotent where possible.

-- Enums
DO $$ BEGIN
  CREATE TYPE "OrderSettlementStatus" AS ENUM ('HELD', 'RELEASABLE', 'RELEASED', 'REFUNDED', 'CANCELLED');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE "PayoutRequestStatus" AS ENUM ('PENDING', 'PROCESSING', 'PAID', 'FAILED', 'REJECTED');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Preserve status values while converting text → enum
ALTER TABLE "order_settlements" ALTER COLUMN "status" DROP DEFAULT;
ALTER TABLE "order_settlements"
  ALTER COLUMN "status" TYPE "OrderSettlementStatus"
  USING (
    CASE upper(status)
      WHEN 'HELD' THEN 'HELD'::"OrderSettlementStatus"
      WHEN 'RELEASABLE' THEN 'RELEASABLE'::"OrderSettlementStatus"
      WHEN 'RELEASED' THEN 'RELEASED'::"OrderSettlementStatus"
      WHEN 'REFUNDED' THEN 'REFUNDED'::"OrderSettlementStatus"
      WHEN 'CANCELLED' THEN 'CANCELLED'::"OrderSettlementStatus"
      ELSE 'HELD'::"OrderSettlementStatus"
    END
  );
ALTER TABLE "order_settlements" ALTER COLUMN "status" SET DEFAULT 'HELD'::"OrderSettlementStatus";

ALTER TABLE "payout_requests" ALTER COLUMN "status" DROP DEFAULT;
ALTER TABLE "payout_requests"
  ALTER COLUMN "status" TYPE "PayoutRequestStatus"
  USING (
    CASE upper(status)
      WHEN 'PENDING' THEN 'PENDING'::"PayoutRequestStatus"
      WHEN 'PROCESSING' THEN 'PROCESSING'::"PayoutRequestStatus"
      WHEN 'PAID' THEN 'PAID'::"PayoutRequestStatus"
      WHEN 'FAILED' THEN 'FAILED'::"PayoutRequestStatus"
      WHEN 'REJECTED' THEN 'REJECTED'::"PayoutRequestStatus"
      ELSE 'PENDING'::"PayoutRequestStatus"
    END
  );
ALTER TABLE "payout_requests" ALTER COLUMN "status" SET DEFAULT 'PENDING'::"PayoutRequestStatus";

-- Helper to add FK if missing
CREATE OR REPLACE FUNCTION _lani_add_fk(tbl text, cons text, ddl text) RETURNS void AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = cons
  ) THEN
    EXECUTE ddl;
  END IF;
END;
$$ LANGUAGE plpgsql;

SELECT _lani_add_fk('cart_items','cart_items_productId_fkey',
  'ALTER TABLE "cart_items" ADD CONSTRAINT "cart_items_productId_fkey" FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('cart_items','cart_items_variantId_fkey',
  'ALTER TABLE "cart_items" ADD CONSTRAINT "cart_items_variantId_fkey" FOREIGN KEY ("variantId") REFERENCES "product_variants"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('wishlist_items','wishlist_items_productId_fkey',
  'ALTER TABLE "wishlist_items" ADD CONSTRAINT "wishlist_items_productId_fkey" FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('seller_notifications','seller_notifications_sellerId_fkey',
  'ALTER TABLE "seller_notifications" ADD CONSTRAINT "seller_notifications_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('seller_notifications','seller_notifications_staffId_fkey',
  'ALTER TABLE "seller_notifications" ADD CONSTRAINT "seller_notifications_staffId_fkey" FOREIGN KEY ("staffId") REFERENCES "seller_staff"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('product_insight_events','product_insight_events_sellerId_fkey',
  'ALTER TABLE "product_insight_events" ADD CONSTRAINT "product_insight_events_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('rfqs','rfqs_buyerId_fkey',
  'ALTER TABLE "rfqs" ADD CONSTRAINT "rfqs_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('saved_sellers','saved_sellers_buyerId_fkey',
  'ALTER TABLE "saved_sellers" ADD CONSTRAINT "saved_sellers_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('loyalty_accounts','loyalty_accounts_buyerId_fkey',
  'ALTER TABLE "loyalty_accounts" ADD CONSTRAINT "loyalty_accounts_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('order_threads','order_threads_orderId_fkey',
  'ALTER TABLE "order_threads" ADD CONSTRAINT "order_threads_orderId_fkey" FOREIGN KEY ("orderId") REFERENCES "orders"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('order_threads','order_threads_sellerId_fkey',
  'ALTER TABLE "order_threads" ADD CONSTRAINT "order_threads_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('order_threads','order_threads_buyerId_fkey',
  'ALTER TABLE "order_threads" ADD CONSTRAINT "order_threads_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('orders','orders_buyerId_fkey',
  'ALTER TABLE "orders" ADD CONSTRAINT "orders_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('order_lines','order_lines_productId_fkey',
  'ALTER TABLE "order_lines" ADD CONSTRAINT "order_lines_productId_fkey" FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE RESTRICT ON UPDATE CASCADE');
SELECT _lani_add_fk('order_lines','order_lines_variantId_fkey',
  'ALTER TABLE "order_lines" ADD CONSTRAINT "order_lines_variantId_fkey" FOREIGN KEY ("variantId") REFERENCES "product_variants"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('wallet_ledger_entries','wallet_ledger_entries_sellerId_fkey',
  'ALTER TABLE "wallet_ledger_entries" ADD CONSTRAINT "wallet_ledger_entries_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('order_settlements','order_settlements_orderId_fkey',
  'ALTER TABLE "order_settlements" ADD CONSTRAINT "order_settlements_orderId_fkey" FOREIGN KEY ("orderId") REFERENCES "orders"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('order_settlements','order_settlements_sellerId_fkey',
  'ALTER TABLE "order_settlements" ADD CONSTRAINT "order_settlements_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');
SELECT _lani_add_fk('platform_ledger_entries','platform_ledger_entries_sellerId_fkey',
  'ALTER TABLE "platform_ledger_entries" ADD CONSTRAINT "platform_ledger_entries_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE SET NULL ON UPDATE CASCADE');
SELECT _lani_add_fk('payout_requests','payout_requests_sellerId_fkey',
  'ALTER TABLE "payout_requests" ADD CONSTRAINT "payout_requests_sellerId_fkey" FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE');

DROP FUNCTION IF EXISTS _lani_add_fk(text, text, text);

-- Note: security_scans.sellerId stays free-form (platform sentinel "__platform__").
-- Note: product_insight_events.productId stays without FK (historical orphans).
