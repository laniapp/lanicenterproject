-- Monetization foundation: ListingPromotion, BuyerMembership, DealCampaign slots, platform coupons.

-- DealCampaign paid slot fields
ALTER TABLE "deal_campaigns" ADD COLUMN IF NOT EXISTS "slot" TEXT;
ALTER TABLE "deal_campaigns" ADD COLUMN IF NOT EXISTS "priority" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "deal_campaigns" ADD COLUMN IF NOT EXISTS "paidUntil" TIMESTAMP(3);
ALTER TABLE "deal_campaigns" ADD COLUMN IF NOT EXISTS "priceIqd" INTEGER;
CREATE INDEX IF NOT EXISTS "deal_campaigns_isActive_priority_idx" ON "deal_campaigns"("isActive", "priority");

-- Listing promotions inventory
CREATE TABLE IF NOT EXISTS "listing_promotions" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "productId" TEXT,
    "categoryId" TEXT,
    "dealCampaignId" TEXT,
    "kind" TEXT NOT NULL,
    "startsAt" TIMESTAMP(3) NOT NULL,
    "endsAt" TIMESTAMP(3) NOT NULL,
    "amountIqd" INTEGER NOT NULL DEFAULT 0,
    "priority" INTEGER NOT NULL DEFAULT 0,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "payload" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "listing_promotions_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "listing_promotions_kind_isActive_endsAt_idx" ON "listing_promotions"("kind", "isActive", "endsAt");
CREATE INDEX IF NOT EXISTS "listing_promotions_productId_idx" ON "listing_promotions"("productId");
CREATE INDEX IF NOT EXISTS "listing_promotions_categoryId_idx" ON "listing_promotions"("categoryId");
CREATE INDEX IF NOT EXISTS "listing_promotions_sellerId_createdAt_idx" ON "listing_promotions"("sellerId", "createdAt");

ALTER TABLE "listing_promotions" DROP CONSTRAINT IF EXISTS "listing_promotions_sellerId_fkey";
ALTER TABLE "listing_promotions" ADD CONSTRAINT "listing_promotions_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "listing_promotions" DROP CONSTRAINT IF EXISTS "listing_promotions_productId_fkey";
ALTER TABLE "listing_promotions" ADD CONSTRAINT "listing_promotions_productId_fkey"
  FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE SET NULL ON UPDATE CASCADE;

ALTER TABLE "listing_promotions" DROP CONSTRAINT IF EXISTS "listing_promotions_dealCampaignId_fkey";
ALTER TABLE "listing_promotions" ADD CONSTRAINT "listing_promotions_dealCampaignId_fkey"
  FOREIGN KEY ("dealCampaignId") REFERENCES "deal_campaigns"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Buyer membership (Market Plus)
CREATE TABLE IF NOT EXISTS "buyer_memberships" (
    "id" TEXT NOT NULL,
    "buyerId" TEXT NOT NULL,
    "plan" TEXT NOT NULL DEFAULT 'PLUS',
    "startsAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "endsAt" TIMESTAMP(3) NOT NULL,
    "amountIqd" INTEGER NOT NULL DEFAULT 0,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "buyer_memberships_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "buyer_memberships_buyerId_isActive_endsAt_idx"
  ON "buyer_memberships"("buyerId", "isActive", "endsAt");

ALTER TABLE "buyer_memberships" DROP CONSTRAINT IF EXISTS "buyer_memberships_buyerId_fkey";
ALTER TABLE "buyer_memberships" ADD CONSTRAINT "buyer_memberships_buyerId_fkey"
  FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Platform coupons: ensure table exists (historically created via db push)
CREATE TABLE IF NOT EXISTS "coupons" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "value" INTEGER NOT NULL,
    "minOrderIqd" INTEGER NOT NULL DEFAULT 0,
    "maxUses" INTEGER,
    "usedCount" INTEGER NOT NULL DEFAULT 0,
    "startsAt" TIMESTAMP(3),
    "endsAt" TIMESTAMP(3),
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "coupons_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "coupons_sellerId_code_key" ON "coupons"("sellerId", "code");
CREATE INDEX IF NOT EXISTS "coupons_sellerId_isActive_idx" ON "coupons"("sellerId", "isActive");

-- Platform coupons: sellerId nullable + fundedBy
ALTER TABLE "coupons" ALTER COLUMN "sellerId" DROP NOT NULL;
ALTER TABLE "coupons" ADD COLUMN IF NOT EXISTS "fundedBy" TEXT NOT NULL DEFAULT 'SELLER';
CREATE INDEX IF NOT EXISTS "coupons_code_isActive_idx" ON "coupons"("code", "isActive");

-- Default platform monetization settings
INSERT INTO "settings" ("key", "value", "updatedAt") VALUES
  ('platform:freeShippingThresholdIqd', '150000', CURRENT_TIMESTAMP),
  ('platform:marketPlusPriceIqd', '15000', CURRENT_TIMESTAMP),
  ('platform:marketPlusDays', '30', CURRENT_TIMESTAMP),
  ('platform:verifiedBadgePriceIqd', '50000', CURRENT_TIMESTAMP),
  ('platform:fastBadgePriceIqd', '25000', CURRENT_TIMESTAMP),
  ('platform:bumpPriceIqd', '10000', CURRENT_TIMESTAMP),
  ('platform:heroSlotPriceIqd', '100000', CURRENT_TIMESTAMP),
  ('platform:dealsSlotPriceIqd', '40000', CURRENT_TIMESTAMP),
  ('platform:sponsoredFeedPriceIqd', '30000', CURRENT_TIMESTAMP),
  ('platform:sponsoredSearchPriceIqd', '30000', CURRENT_TIMESTAMP),
  ('platform:categoryPinPriceIqd', '35000', CURRENT_TIMESTAMP),
  ('platform:videoFeedPriceIqd', '20000', CURRENT_TIMESTAMP),
  ('platform:cityBoostPriceIqd', '15000', CURRENT_TIMESTAMP),
  ('platform:bnplPartnerFeePercent', '2', CURRENT_TIMESTAMP),
  ('platform:bnplDefaultMonths', '10', CURRENT_TIMESTAMP),
  ('platform:bnplEnabled', 'true', CURRENT_TIMESTAMP)
ON CONFLICT ("key") DO NOTHING;
