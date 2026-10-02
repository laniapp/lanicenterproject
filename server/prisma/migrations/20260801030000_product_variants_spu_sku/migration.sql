-- SPU/SKU: ProductVariant under Product; migrate legacy product sku/price/stock into one variant each.

CREATE TABLE IF NOT EXISTS "product_variants" (
  "id" TEXT NOT NULL,
  "productId" TEXT NOT NULL,
  "sku" TEXT NOT NULL,
  "attributes" JSONB NOT NULL DEFAULT '{}',
  "imageUrl" TEXT,
  "retailPrice" DECIMAL(12,2) NOT NULL DEFAULT 0,
  "wholesalePrice" DECIMAL(12,2),
  "dividerPrice" DECIMAL(12,2),
  "stock" INTEGER NOT NULL DEFAULT 0,
  "stockReserved" INTEGER NOT NULL DEFAULT 0,
  "isAvailable" BOOLEAN NOT NULL DEFAULT true,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "product_variants_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "product_variants_sku_key" ON "product_variants"("sku");
CREATE INDEX IF NOT EXISTS "product_variants_productId_idx" ON "product_variants"("productId");

-- Backfill one default variant per existing product (idempotent).
INSERT INTO "product_variants" (
  "id", "productId", "sku", "attributes", "imageUrl",
  "retailPrice", "wholesalePrice", "dividerPrice",
  "stock", "stockReserved", "isAvailable", "createdAt", "updatedAt"
)
SELECT
  gen_random_uuid()::text,
  p."id",
  COALESCE(NULLIF(p."sku", ''), 'LEGACY-' || LEFT(p."id", 8)),
  jsonb_strip_nulls(jsonb_build_object(
    'Color', NULLIF(p."colors", ''),
    'Size', NULLIF(p."size", '')
  )),
  p."image",
  COALESCE(p."retailPriceUsd", p."basePriceUsd", 0),
  NULLIF(p."wholesalePriceUsd", 0),
  p."dividerPriceUsd",
  GREATEST(0, COALESCE(p."stockSuly", 0) + COALESCE(p."stockErbil", 0)),
  GREATEST(0, COALESCE(p."stockReserved", 0)),
  COALESCE(p."isAvailable", true),
  NOW(),
  NOW()
FROM "products" p
WHERE NOT EXISTS (
  SELECT 1 FROM "product_variants" v WHERE v."productId" = p."id"
)
ON CONFLICT ("sku") DO NOTHING;

ALTER TABLE "product_variants"
  DROP CONSTRAINT IF EXISTS "product_variants_productId_fkey";
ALTER TABLE "product_variants"
  ADD CONSTRAINT "product_variants_productId_fkey"
  FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "attributeOptions" JSONB;

-- Drop legacy SPU-level sku / prices / warehouse stock (after backfill).
ALTER TABLE "products" DROP CONSTRAINT IF EXISTS "products_sku_key";
DROP INDEX IF EXISTS "products_sku_key";

ALTER TABLE "products" DROP COLUMN IF EXISTS "sku";
ALTER TABLE "products" DROP COLUMN IF EXISTS "barcode";
ALTER TABLE "products" DROP COLUMN IF EXISTS "paidPriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "wholesalePriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "retailPriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "dividerPriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "costPriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "basePriceUsd";
ALTER TABLE "products" DROP COLUMN IF EXISTS "stockSuly";
ALTER TABLE "products" DROP COLUMN IF EXISTS "stockErbil";
ALTER TABLE "products" DROP COLUMN IF EXISTS "stockReserved";
