-- 30-day buyer account deletion grace. No deletedAt.
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "deletionRequestedAt" TIMESTAMP(3);
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "deletionEffectiveAt" TIMESTAMP(3);
