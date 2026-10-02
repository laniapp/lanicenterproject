-- Market Plus purchase lifecycle (multi-plan, payment methods, no refunds).

CREATE TABLE IF NOT EXISTS "membership_purchases" (
    "id" TEXT NOT NULL,
    "buyerId" TEXT NOT NULL,
    "planId" TEXT NOT NULL,
    "planDays" INTEGER NOT NULL,
    "amountIqd" INTEGER NOT NULL,
    "paymentMethod" TEXT NOT NULL,
    "paymentStatus" TEXT NOT NULL DEFAULT 'PENDING',
    "membershipId" TEXT,
    "externalPaymentId" TEXT,
    "reservedUntil" TIMESTAMP(3),
    "paymentMeta" JSONB,
    "refundable" BOOLEAN NOT NULL DEFAULT false,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "membership_purchases_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "membership_purchases_buyerId_createdAt_idx"
  ON "membership_purchases"("buyerId", "createdAt");
CREATE INDEX IF NOT EXISTS "membership_purchases_externalPaymentId_idx"
  ON "membership_purchases"("externalPaymentId");
CREATE INDEX IF NOT EXISTS "membership_purchases_paymentStatus_idx"
  ON "membership_purchases"("paymentStatus");

ALTER TABLE "membership_purchases" DROP CONSTRAINT IF EXISTS "membership_purchases_buyerId_fkey";
ALTER TABLE "membership_purchases" ADD CONSTRAINT "membership_purchases_buyerId_fkey"
  FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE;
