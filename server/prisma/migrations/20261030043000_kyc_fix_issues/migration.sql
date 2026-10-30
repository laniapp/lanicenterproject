-- Structured KYC send-back issues on seller profile (cleared on resubmit).
ALTER TABLE "seller_kyc_profiles" ADD COLUMN IF NOT EXISTS "fixIssues" JSONB;
