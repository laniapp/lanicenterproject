-- Hardening: ProductInsightEvent→Product FK, SecurityScan→Seller FK (nullable),
-- Order.paymentStatus enum, cleanup platform sentinel.

-- ---------------------------------------------------------------------------
-- 1) ProductInsightEvent.productId → products (delete orphans, CASCADE)
-- ---------------------------------------------------------------------------
DELETE FROM "product_insight_events" pie
WHERE NOT EXISTS (
  SELECT 1 FROM "products" p WHERE p."id" = pie."productId"
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'product_insight_events_productId_fkey'
  ) THEN
    ALTER TABLE "product_insight_events"
      ADD CONSTRAINT "product_insight_events_productId_fkey"
      FOREIGN KEY ("productId") REFERENCES "products"("id")
      ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2) SecurityScan.sellerId → sellers (nullable; __platform__ → NULL)
-- ---------------------------------------------------------------------------
ALTER TABLE "security_scans" ALTER COLUMN "sellerId" DROP NOT NULL;

UPDATE "security_scans"
SET "sellerId" = NULL
WHERE "sellerId" = '__platform__';

-- Drop any orphan sellerIds that are not real sellers (keep NULL)
UPDATE "security_scans" ss
SET "sellerId" = NULL
WHERE ss."sellerId" IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM "sellers" s WHERE s."id" = ss."sellerId");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'security_scans_sellerId_fkey'
  ) THEN
    ALTER TABLE "security_scans"
      ADD CONSTRAINT "security_scans_sellerId_fkey"
      FOREIGN KEY ("sellerId") REFERENCES "sellers"("id")
      ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 3) Order.paymentStatus → PaymentStatus enum
-- ---------------------------------------------------------------------------
CREATE TYPE "PaymentStatus" AS ENUM (
  'NOT_REQUIRED',
  'PENDING',
  'PROCESSING',
  'PAID',
  'FAILED',
  'CANCELLED',
  'EXPIRED',
  'EXCEPTION'
);

-- Normalize unknown / empty values before cast
UPDATE "orders"
SET "paymentStatus" = CASE
  WHEN UPPER(TRIM("paymentStatus")) IN (
    'NOT_REQUIRED', 'PENDING', 'PROCESSING', 'PAID',
    'FAILED', 'CANCELLED', 'EXPIRED', 'EXCEPTION'
  ) THEN UPPER(TRIM("paymentStatus"))
  WHEN "paymentMethod" = 'COD' OR "paymentMethod" IS NULL OR TRIM("paymentMethod") = ''
    THEN 'NOT_REQUIRED'
  ELSE 'PENDING'
END;

ALTER TABLE "orders"
  ALTER COLUMN "paymentStatus" DROP DEFAULT,
  ALTER COLUMN "paymentStatus" TYPE "PaymentStatus"
    USING ("paymentStatus"::"PaymentStatus"),
  ALTER COLUMN "paymentStatus" SET DEFAULT 'NOT_REQUIRED'::"PaymentStatus";
