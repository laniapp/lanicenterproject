-- Wholesaler/divider-only signup metadata + dropship catalog/fulfillment
ALTER TABLE "sellers" ALTER COLUMN "businessType" SET DEFAULT 'JWMLA_SELLER';

ALTER TABLE "supplier_applications" ADD COLUMN IF NOT EXISTS "businessType" TEXT NOT NULL DEFAULT 'JWMLA_SELLER';

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "fulfillmentMode" TEXT NOT NULL DEFAULT 'STOCK';
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sourceStore" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sourceUrl" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sourceExternalId" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sourceCurrency" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sourceCostIqd" DECIMAL(12,2);
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "dropshipStatus" TEXT NOT NULL DEFAULT 'READY';

CREATE INDEX IF NOT EXISTS "products_fulfillmentMode_sourceStore_idx"
  ON "products"("fulfillmentMode", "sourceStore");

CREATE TABLE IF NOT EXISTS "dropship_fulfillments" (
    "id" TEXT NOT NULL,
    "orderId" TEXT NOT NULL,
    "orderItemId" TEXT,
    "productId" TEXT,
    "sellerId" TEXT,
    "sourceStore" TEXT NOT NULL,
    "sourceExternalId" TEXT,
    "sourceUrl" TEXT,
    "quantity" INTEGER NOT NULL DEFAULT 1,
    "status" TEXT NOT NULL DEFAULT 'QUEUED',
    "externalOrderId" TEXT,
    "trackingNumber" TEXT,
    "trackingUrl" TEXT,
    "lastError" TEXT,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "purchasedAt" TIMESTAMP(3),
    "shippedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "dropship_fulfillments_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "dropship_fulfillments_status_createdAt_idx"
  ON "dropship_fulfillments"("status", "createdAt");
CREATE INDEX IF NOT EXISTS "dropship_fulfillments_orderId_idx"
  ON "dropship_fulfillments"("orderId");
CREATE INDEX IF NOT EXISTS "dropship_fulfillments_sellerId_status_idx"
  ON "dropship_fulfillments"("sellerId", "status");

DO $$ BEGIN
  ALTER TABLE "dropship_fulfillments"
    ADD CONSTRAINT "dropship_fulfillments_orderId_fkey"
    FOREIGN KEY ("orderId") REFERENCES "orders"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  ALTER TABLE "dropship_fulfillments"
    ADD CONSTRAINT "dropship_fulfillments_orderItemId_fkey"
    FOREIGN KEY ("orderItemId") REFERENCES "order_lines"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  ALTER TABLE "dropship_fulfillments"
    ADD CONSTRAINT "dropship_fulfillments_productId_fkey"
    FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  ALTER TABLE "dropship_fulfillments"
    ADD CONSTRAINT "dropship_fulfillments_sellerId_fkey"
    FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
