-- Buyer wallet ledger and online top-ups. Seller money stays on wallet_ledger_entries.

CREATE TABLE IF NOT EXISTS "buyer_wallet_ledger_entries" (
  "id" TEXT NOT NULL,
  "buyerId" TEXT NOT NULL,
  "provider" TEXT NOT NULL,
  "direction" TEXT NOT NULL,
  "amountIqd" DECIMAL(15,2) NOT NULL,
  "orderId" TEXT,
  "note" TEXT,
  "idempotencyKey" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "buyer_wallet_ledger_entries_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "buyer_wallet_ledger_entries_idempotencyKey_key"
  ON "buyer_wallet_ledger_entries"("idempotencyKey");

CREATE INDEX IF NOT EXISTS "buyer_wallet_ledger_entries_buyerId_createdAt_idx"
  ON "buyer_wallet_ledger_entries"("buyerId", "createdAt");

DO $$ BEGIN
  ALTER TABLE "buyer_wallet_ledger_entries"
    ADD CONSTRAINT "buyer_wallet_ledger_entries_buyerId_fkey"
    FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

CREATE TABLE IF NOT EXISTS "wallet_topups" (
  "id" TEXT NOT NULL,
  "accountKind" TEXT NOT NULL,
  "buyerId" TEXT,
  "sellerId" TEXT,
  "amountIqd" INTEGER NOT NULL,
  "paymentMethod" TEXT NOT NULL,
  "paymentStatus" TEXT NOT NULL DEFAULT 'PENDING',
  "externalPaymentId" TEXT,
  "paymentMeta" JSONB,
  "reservedUntil" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "wallet_topups_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "wallet_topups_buyerId_createdAt_idx"
  ON "wallet_topups"("buyerId", "createdAt");

CREATE INDEX IF NOT EXISTS "wallet_topups_sellerId_createdAt_idx"
  ON "wallet_topups"("sellerId", "createdAt");

CREATE INDEX IF NOT EXISTS "wallet_topups_externalPaymentId_idx"
  ON "wallet_topups"("externalPaymentId");
