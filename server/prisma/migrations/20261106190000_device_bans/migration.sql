-- Device ban keys are SHA-256 only. The phone IMEI is not stored.

CREATE TABLE IF NOT EXISTS "device_bans" (
  "id" TEXT NOT NULL,
  "keyHash" VARCHAR(64) NOT NULL,
  "kind" VARCHAR(16) NOT NULL,
  "platform" VARCHAR(16),
  "reason" VARCHAR(240),
  "isActive" BOOLEAN NOT NULL DEFAULT true,
  "sourceKind" VARCHAR(32),
  "sourceId" VARCHAR(64),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "device_bans_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "device_bans_keyHash_key" ON "device_bans"("keyHash");
CREATE INDEX IF NOT EXISTS "device_bans_isActive_idx" ON "device_bans"("isActive");

CREATE TABLE IF NOT EXISTS "seen_devices" (
  "id" TEXT NOT NULL,
  "keyHash" VARCHAR(64) NOT NULL,
  "kind" VARCHAR(16) NOT NULL,
  "platform" VARCHAR(16),
  "accountKind" VARCHAR(32) NOT NULL,
  "accountId" VARCHAR(64) NOT NULL,
  "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seen_devices_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "seen_devices_keyHash_accountKind_accountId_key"
  ON "seen_devices"("keyHash", "accountKind", "accountId");
CREATE INDEX IF NOT EXISTS "seen_devices_accountKind_accountId_idx"
  ON "seen_devices"("accountKind", "accountId");
