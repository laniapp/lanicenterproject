-- Platform operator MFA + fine-grained permissions
ALTER TABLE "platform_operators" ADD COLUMN IF NOT EXISTS "permissions" JSONB;
ALTER TABLE "platform_operators" ADD COLUMN IF NOT EXISTS "mfaSecret" TEXT;
ALTER TABLE "platform_operators" ADD COLUMN IF NOT EXISTS "mfaEnabled" BOOLEAN NOT NULL DEFAULT false;
