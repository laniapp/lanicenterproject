-- Authenticator (TOTP) for buyer accounts
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "mfaSecret" TEXT;
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "mfaEnabled" BOOLEAN NOT NULL DEFAULT false;
