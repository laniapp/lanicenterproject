-- Ensure buyer_addresses exists before adding coords
-- (table was missing from early baseline; greenfield migrate deploy failed here)
CREATE TABLE IF NOT EXISTS "buyer_addresses" (
    "id" TEXT NOT NULL,
    "buyerId" TEXT NOT NULL,
    "fullName" TEXT NOT NULL,
    "phone" TEXT NOT NULL,
    "governorate" TEXT NOT NULL,
    "district" TEXT NOT NULL,
    "landmark" TEXT NOT NULL,
    "latitude" DOUBLE PRECISION,
    "longitude" DOUBLE PRECISION,
    "isDefault" BOOLEAN NOT NULL DEFAULT false,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "buyer_addresses_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "buyer_addresses_buyerId_idx" ON "buyer_addresses"("buyerId");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'buyer_addresses_buyerId_fkey'
  ) THEN
    ALTER TABLE "buyer_addresses"
      ADD CONSTRAINT "buyer_addresses_buyerId_fkey"
      FOREIGN KEY ("buyerId") REFERENCES "buyers"("id")
      ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- AlterTable
ALTER TABLE "buyer_addresses" ADD COLUMN IF NOT EXISTS "latitude" DOUBLE PRECISION;
ALTER TABLE "buyer_addresses" ADD COLUMN IF NOT EXISTS "longitude" DOUBLE PRECISION;

-- AlterTable
ALTER TABLE "orders" ADD COLUMN IF NOT EXISTS "latitude" DOUBLE PRECISION;
ALTER TABLE "orders" ADD COLUMN IF NOT EXISTS "longitude" DOUBLE PRECISION;
