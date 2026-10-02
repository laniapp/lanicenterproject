-- Marketplace foundations (Phase 0+): product merchandising, inquiries/RFQ, follows, Q&A, deals, shipping zones

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "condition" TEXT NOT NULL DEFAULT 'NEW';
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "listPrice" DECIMAL(12,2);
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "salePrice" DECIMAL(12,2);
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "laniChoice" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "fastShipHours" INTEGER;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "sampleAvailable" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "soldCount" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "reorderRate" DOUBLE PRECISION;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "inTheBox" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "warrantyText" TEXT;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "keyAttributes" JSONB;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "customization" JSONB;
ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "dealEndsAt" TIMESTAMP(3);

CREATE TABLE IF NOT EXISTS "inquiries" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "buyerId" TEXT,
  "productId" TEXT,
  "qty" INTEGER,
  "city" TEXT,
  "message" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "sellerReply" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "inquiries_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "inquiries_sellerId_createdAt_idx" ON "inquiries"("sellerId", "createdAt");
CREATE INDEX IF NOT EXISTS "inquiries_buyerId_idx" ON "inquiries"("buyerId");

CREATE TABLE IF NOT EXISTS "rfqs" (
  "id" TEXT NOT NULL,
  "buyerId" TEXT,
  "title" TEXT NOT NULL,
  "details" TEXT NOT NULL,
  "qty" INTEGER,
  "city" TEXT,
  "deadline" TIMESTAMP(3),
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "rfqs_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "rfq_quotes" (
  "id" TEXT NOT NULL,
  "rfqId" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "unitPriceIqd" DECIMAL(12,2),
  "message" TEXT,
  "status" TEXT NOT NULL DEFAULT 'PENDING',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "rfq_quotes_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "rfq_quotes_rfqId_idx" ON "rfq_quotes"("rfqId");
CREATE INDEX IF NOT EXISTS "rfq_quotes_sellerId_idx" ON "rfq_quotes"("sellerId");

CREATE TABLE IF NOT EXISTS "saved_sellers" (
  "id" TEXT NOT NULL,
  "buyerId" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "saved_sellers_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "saved_sellers_buyerId_sellerId_key" ON "saved_sellers"("buyerId", "sellerId");

CREATE TABLE IF NOT EXISTS "product_questions" (
  "id" TEXT NOT NULL,
  "productId" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "buyerId" TEXT,
  "question" TEXT NOT NULL,
  "answer" TEXT,
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "upvotes" INTEGER NOT NULL DEFAULT 0,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "product_questions_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "product_questions_productId_idx" ON "product_questions"("productId");

CREATE TABLE IF NOT EXISTS "deal_campaigns" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT,
  "titleEn" TEXT NOT NULL,
  "titleCkb" TEXT,
  "titleAr" TEXT,
  "startsAt" TIMESTAMP(3) NOT NULL,
  "endsAt" TIMESTAMP(3) NOT NULL,
  "isActive" BOOLEAN NOT NULL DEFAULT true,
  "bannerUrl" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "deal_campaigns_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "shipping_zones" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "governorate" TEXT NOT NULL,
  "district" TEXT,
  "feeIqd" INTEGER NOT NULL DEFAULT 0,
  "etaHoursMin" INTEGER,
  "etaHoursMax" INTEGER,
  "codAllowed" BOOLEAN NOT NULL DEFAULT true,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "shipping_zones_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "shipping_zones_sellerId_gov_idx" ON "shipping_zones"("sellerId", "governorate");

CREATE TABLE IF NOT EXISTS "loyalty_accounts" (
  "id" TEXT NOT NULL,
  "buyerId" TEXT NOT NULL,
  "points" INTEGER NOT NULL DEFAULT 0,
  "tier" TEXT NOT NULL DEFAULT 'BRONZE',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "loyalty_accounts_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "loyalty_accounts_buyerId_key" ON "loyalty_accounts"("buyerId");

CREATE TABLE IF NOT EXISTS "marketplace_feature_flags" (
  "key" TEXT NOT NULL,
  "enabled" BOOLEAN NOT NULL DEFAULT false,
  "payload" JSONB,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "marketplace_feature_flags_pkey" PRIMARY KEY ("key")
);
