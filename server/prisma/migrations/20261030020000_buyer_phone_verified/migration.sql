-- Buyer phone verification gate (OTP-proven mobiles only for locked actions).
-- Do NOT auto-verify existing phones — Google / profile-typed numbers stay locked until OTP.
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "phoneVerified" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "phoneVerifiedAt" TIMESTAMP(3);
