-- Seller promo/badge purchase lifecycle (wallet + online payment methods).

CREATE TABLE IF NOT EXISTS "seller_monetization_purchases" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "skuType" TEXT NOT NULL,
    "skuId" TEXT NOT NULL,
    "productId" TEXT,
    "categoryId" TEXT,
    "amountIqd" INTEGER NOT NULL,
    "durationHours" INTEGER,
    "paymentMethod" TEXT NOT NULL,
    "paymentStatus" TEXT NOT NULL DEFAULT 'PENDING',
    "promotionId" TEXT,
    "externalPaymentId" TEXT,
    "reservedUntil" TIMESTAMP(3),
    "paymentMeta" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "seller_monetization_purchases_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "seller_monetization_purchases_sellerId_createdAt_idx"
  ON "seller_monetization_purchases"("sellerId", "createdAt");
CREATE INDEX IF NOT EXISTS "seller_monetization_purchases_externalPaymentId_idx"
  ON "seller_monetization_purchases"("externalPaymentId");
CREATE INDEX IF NOT EXISTS "seller_monetization_purchases_paymentStatus_idx"
  ON "seller_monetization_purchases"("paymentStatus");

ALTER TABLE "seller_monetization_purchases" DROP CONSTRAINT IF EXISTS "seller_monetization_purchases_sellerId_fkey";
ALTER TABLE "seller_monetization_purchases" ADD CONSTRAINT "seller_monetization_purchases_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;
