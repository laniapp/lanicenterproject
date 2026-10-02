-- Free-form item fields on SKUs + product-level cost/barcode.

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "costPrice" DECIMAL(12,2);
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "barcode" TEXT;

ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "titleEn" TEXT;
ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "titleCkb" TEXT;
ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "titleAr" TEXT;
ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "description" TEXT;
ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "customText" TEXT;
