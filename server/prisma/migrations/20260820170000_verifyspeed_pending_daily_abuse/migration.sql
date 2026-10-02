-- Persist VerifySpeed deeplink sessions (survive API restart / multi-instance)
CREATE TABLE IF NOT EXISTS "verifyspeed_pending" (
    "verificationKey" TEXT NOT NULL,
    "expectedPhone" TEXT NOT NULL,
    "methodName" TEXT NOT NULL,
    "language" TEXT NOT NULL DEFAULT 'en',
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "verifyspeed_pending_pkey" PRIMARY KEY ("verificationKey")
);
CREATE INDEX IF NOT EXISTS "verifyspeed_pending_expiresAt_idx" ON "verifyspeed_pending"("expiresAt");

-- Daily abuse counters (Asia/Baghdad day) for OTP / VerifySpeed starts
CREATE TABLE IF NOT EXISTS "daily_abuse_counters" (
    "id" TEXT NOT NULL,
    "day" TEXT NOT NULL,
    "action" TEXT NOT NULL,
    "keyType" TEXT NOT NULL,
    "keyHash" TEXT NOT NULL,
    "count" INTEGER NOT NULL DEFAULT 0,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "daily_abuse_counters_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "daily_abuse_counters_day_action_keyType_keyHash_key"
  ON "daily_abuse_counters"("day", "action", "keyType", "keyHash");
CREATE INDEX IF NOT EXISTS "daily_abuse_counters_day_action_idx"
  ON "daily_abuse_counters"("day", "action");
