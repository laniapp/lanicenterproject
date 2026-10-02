-- Google-style seller security: revocable sessions, trusted devices, auth challenges, lockout.

CREATE TYPE "SellerAuthChallengeKind" AS ENUM (
  'MFA_LOGIN',
  'NEW_DEVICE',
  'PASSKEY_REG',
  'PASSKEY_AUTH',
  'TOTP_ENROLL',
  'PHONE_CHANGE',
  'ENABLE_2FA'
);

ALTER TABLE "seller_staff"
  ADD COLUMN IF NOT EXISTS "failedLoginCount" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS "failedLoginWindowAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "lockoutUntil" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "mfaRequiredAfter" TIMESTAMP(3);

CREATE INDEX IF NOT EXISTS "seller_staff_lockoutUntil_idx" ON "seller_staff"("lockoutUntil");
CREATE INDEX IF NOT EXISTS "seller_staff_mfaRequiredAfter_idx" ON "seller_staff"("mfaRequiredAfter");

CREATE TABLE IF NOT EXISTS "seller_security_sessions" (
  "id" TEXT NOT NULL,
  "sellerStaffId" TEXT NOT NULL,
  "sellerId" TEXT,
  "sessionIdHash" TEXT NOT NULL,
  "csrfSecretHash" TEXT,
  "deviceIdHash" TEXT,
  "deviceLabel" TEXT,
  "ipAddress" TEXT,
  "userAgent" TEXT,
  "mfaVerifiedAt" TIMESTAMP(3),
  "deviceVerifiedAt" TIMESTAMP(3),
  "absoluteExpiresAt" TIMESTAMP(3) NOT NULL,
  "idleExpiresAt" TIMESTAMP(3) NOT NULL,
  "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "revokedAt" TIMESTAMP(3),
  "revokeReason" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seller_security_sessions_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "seller_security_sessions_sessionIdHash_key"
  ON "seller_security_sessions"("sessionIdHash");
CREATE INDEX IF NOT EXISTS "seller_security_sessions_sellerStaffId_revokedAt_idx"
  ON "seller_security_sessions"("sellerStaffId", "revokedAt");
CREATE INDEX IF NOT EXISTS "seller_security_sessions_deviceIdHash_idx"
  ON "seller_security_sessions"("deviceIdHash");
CREATE INDEX IF NOT EXISTS "seller_security_sessions_idleExpiresAt_idx"
  ON "seller_security_sessions"("idleExpiresAt");
CREATE INDEX IF NOT EXISTS "seller_security_sessions_absoluteExpiresAt_idx"
  ON "seller_security_sessions"("absoluteExpiresAt");

ALTER TABLE "seller_security_sessions"
  DROP CONSTRAINT IF EXISTS "seller_security_sessions_sellerStaffId_fkey";
ALTER TABLE "seller_security_sessions"
  ADD CONSTRAINT "seller_security_sessions_sellerStaffId_fkey"
  FOREIGN KEY ("sellerStaffId") REFERENCES "seller_staff"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE IF NOT EXISTS "seller_trusted_devices" (
  "id" TEXT NOT NULL,
  "sellerStaffId" TEXT NOT NULL,
  "deviceIdHash" TEXT NOT NULL,
  "label" TEXT,
  "ipAddress" TEXT,
  "userAgent" TEXT,
  "trustedUntil" TIMESTAMP(3) NOT NULL,
  "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "revokedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seller_trusted_devices_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "seller_trusted_devices_sellerStaffId_deviceIdHash_key"
  ON "seller_trusted_devices"("sellerStaffId", "deviceIdHash");
CREATE INDEX IF NOT EXISTS "seller_trusted_devices_trustedUntil_idx"
  ON "seller_trusted_devices"("trustedUntil");

ALTER TABLE "seller_trusted_devices"
  DROP CONSTRAINT IF EXISTS "seller_trusted_devices_sellerStaffId_fkey";
ALTER TABLE "seller_trusted_devices"
  ADD CONSTRAINT "seller_trusted_devices_sellerStaffId_fkey"
  FOREIGN KEY ("sellerStaffId") REFERENCES "seller_staff"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE IF NOT EXISTS "seller_auth_challenges" (
  "id" TEXT NOT NULL,
  "sellerStaffId" TEXT,
  "purpose" "SellerAuthChallengeKind" NOT NULL,
  "challengeKey" TEXT NOT NULL,
  "secretHash" TEXT NOT NULL,
  "meta" JSONB,
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "maxAttempts" INTEGER NOT NULL DEFAULT 5,
  "expiresAt" TIMESTAMP(3) NOT NULL,
  "consumedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seller_auth_challenges_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "seller_auth_challenges_challengeKey_key"
  ON "seller_auth_challenges"("challengeKey");
CREATE INDEX IF NOT EXISTS "seller_auth_challenges_sellerStaffId_purpose_idx"
  ON "seller_auth_challenges"("sellerStaffId", "purpose");
CREATE INDEX IF NOT EXISTS "seller_auth_challenges_expiresAt_idx"
  ON "seller_auth_challenges"("expiresAt");

ALTER TABLE "seller_auth_challenges"
  DROP CONSTRAINT IF EXISTS "seller_auth_challenges_sellerStaffId_fkey";
ALTER TABLE "seller_auth_challenges"
  ADD CONSTRAINT "seller_auth_challenges_sellerStaffId_fkey"
  FOREIGN KEY ("sellerStaffId") REFERENCES "seller_staff"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
