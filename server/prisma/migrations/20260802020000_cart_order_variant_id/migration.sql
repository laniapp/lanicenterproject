-- Cart lines keyed by SKU (productId + variantId)
ALTER TABLE "cart_items" ADD COLUMN IF NOT EXISTS "variantId" TEXT;

-- Backfill from first available variant per product
UPDATE "cart_items" ci
SET "variantId" = (
  SELECT pv.id
  FROM "product_variants" pv
  WHERE pv."productId" = ci."productId"
  ORDER BY pv."createdAt" ASC
  LIMIT 1
)
WHERE ci."variantId" IS NULL;

-- Drop lines that cannot be resolved to a SKU
DELETE FROM "cart_items" WHERE "variantId" IS NULL;

-- Replace unique constraint
DROP INDEX IF EXISTS "cart_items_buyerId_productId_key";
CREATE UNIQUE INDEX IF NOT EXISTS "cart_items_buyerId_productId_variantId_key"
  ON "cart_items"("buyerId", "productId", "variantId");
CREATE INDEX IF NOT EXISTS "cart_items_variantId_idx" ON "cart_items"("variantId");

-- Order line SKU snapshot (table may be missing on pre-push baselines)
CREATE TABLE IF NOT EXISTS "order_lines" (
    "id" TEXT NOT NULL,
    "orderId" TEXT NOT NULL,
    "productId" TEXT NOT NULL,
    "sku" TEXT,
    "name" TEXT NOT NULL,
    "quantity" INTEGER NOT NULL,
    "unitPrice" DECIMAL(12,2) NOT NULL,
    "lineTotal" DECIMAL(12,2) NOT NULL,
    "tier" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "order_lines_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "order_lines_orderId_idx" ON "order_lines"("orderId");
CREATE INDEX IF NOT EXISTS "order_lines_productId_idx" ON "order_lines"("productId");

ALTER TABLE "order_lines" ADD COLUMN IF NOT EXISTS "variantId" TEXT;
CREATE INDEX IF NOT EXISTS "order_lines_variantId_idx" ON "order_lines"("variantId");
