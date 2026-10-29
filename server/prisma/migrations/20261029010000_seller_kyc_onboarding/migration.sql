-- Seller KYC onboarding, legal acceptance, forensic events, product archive.

CREATE TYPE "SellerVerificationStatus" AS ENUM ('DRAFT', 'PENDING_REVIEW', 'APPROVED', 'REJECTED', 'SUSPENDED');
CREATE TYPE "SellerKycAccountType" AS ENUM ('INDIVIDUAL', 'COMPANY');
CREATE TYPE "SellerKycDocKind" AS ENUM (
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID',
  'COMPANY_INCORPORATION',
  'COMMERCIAL_LICENSE'
);
CREATE TYPE "SellerKycDocStatus" AS ENUM ('UPLOADED', 'ACCEPTED', 'REJECTED', 'SUPERSEDED');
CREATE TYPE "SellerForensicAction" AS ENUM (
  'SELLER_REGISTER',
  'KYC_SUBMIT',
  'TERMS_ACCEPT',
  'PRODUCT_CREATE',
  'PRODUCT_UPDATE',
  'PRODUCT_ARCHIVE',
  'KYC_APPROVE',
  'KYC_REJECT',
  'SELLER_SUSPEND'
);
CREATE TYPE "WalletRail" AS ENUM ('FIB', 'FASTPAY', 'ZAINCASH');

ALTER TABLE "sellers"
  ADD COLUMN IF NOT EXISTS "verificationStatus" "SellerVerificationStatus" NOT NULL DEFAULT 'DRAFT',
  ADD COLUMN IF NOT EXISTS "rejectionReason" TEXT,
  ADD COLUMN IF NOT EXISTS "verifiedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "verifiedByOperatorId" TEXT,
  ADD COLUMN IF NOT EXISTS "archivedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "archivedReason" TEXT;

CREATE INDEX IF NOT EXISTS "sellers_verificationStatus_idx" ON "sellers"("verificationStatus");

ALTER TABLE "products"
  ADD COLUMN IF NOT EXISTS "archivedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "archivedReason" TEXT;

CREATE TABLE "seller_kyc_profiles" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "accountType" "SellerKycAccountType" NOT NULL,
  "onboardingStep" INTEGER NOT NULL DEFAULT 1,
  "legalFullName" TEXT NOT NULL,
  "dateOfBirth" DATE NOT NULL,
  "phoneE164" TEXT NOT NULL,
  "phoneVerifiedAt" TIMESTAMP(3),
  "walletRail" "WalletRail",
  "walletNumber" TEXT,
  "nationalIdNumber" TEXT,
  "governorate" TEXT,
  "city" TEXT,
  "district" TEXT,
  "addressDetail" TEXT,
  "tradeName" TEXT,
  "storeAddress" TEXT,
  "storeLat" DECIMAL(10,7),
  "storeLng" DECIMAL(10,7),
  "submittedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "seller_kyc_profiles_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "seller_kyc_profiles_sellerId_key" ON "seller_kyc_profiles"("sellerId");
CREATE UNIQUE INDEX "seller_kyc_profiles_nationalIdNumber_key" ON "seller_kyc_profiles"("nationalIdNumber");
CREATE INDEX "seller_kyc_profiles_accountType_idx" ON "seller_kyc_profiles"("accountType");

ALTER TABLE "seller_kyc_profiles"
  ADD CONSTRAINT "seller_kyc_profiles_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE "seller_kyc_documents" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "kind" "SellerKycDocKind" NOT NULL,
  "status" "SellerKycDocStatus" NOT NULL DEFAULT 'UPLOADED',
  "storageKey" TEXT NOT NULL,
  "mimeType" TEXT NOT NULL,
  "byteSize" INTEGER NOT NULL,
  "sha256" TEXT NOT NULL,
  "rejectReason" TEXT,
  "uploadedByStaffId" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "archivedAt" TIMESTAMP(3),
  CONSTRAINT "seller_kyc_documents_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "seller_kyc_documents_sellerId_kind_createdAt_idx"
  ON "seller_kyc_documents"("sellerId", "kind", "createdAt");
CREATE INDEX "seller_kyc_documents_status_idx" ON "seller_kyc_documents"("status");

ALTER TABLE "seller_kyc_documents"
  ADD CONSTRAINT "seller_kyc_documents_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE "seller_legal_acceptances" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "sellerStaffId" TEXT,
  "termsVersion" TEXT NOT NULL,
  "locale" TEXT NOT NULL,
  "docsAuthenticOk" BOOLEAN NOT NULL,
  "liabilityOk" BOOLEAN NOT NULL,
  "acceptedAt" TIMESTAMP(3) NOT NULL,
  "ipAddress" TEXT NOT NULL,
  "userAgent" TEXT,
  "deviceId" TEXT,
  "deviceModel" TEXT,
  "osVersion" TEXT,
  CONSTRAINT "seller_legal_acceptances_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "seller_legal_acceptances_sellerId_acceptedAt_idx"
  ON "seller_legal_acceptances"("sellerId", "acceptedAt");

ALTER TABLE "seller_legal_acceptances"
  ADD CONSTRAINT "seller_legal_acceptances_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE "seller_forensic_events" (
  "id" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "sellerStaffId" TEXT,
  "operatorId" TEXT,
  "action" "SellerForensicAction" NOT NULL,
  "entityType" TEXT,
  "entityId" TEXT,
  "termsVersion" TEXT,
  "ipAddress" TEXT NOT NULL,
  "userAgent" TEXT,
  "deviceId" TEXT,
  "deviceModel" TEXT,
  "osVersion" TEXT,
  "metadata" JSONB,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seller_forensic_events_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "seller_forensic_events_sellerId_createdAt_idx"
  ON "seller_forensic_events"("sellerId", "createdAt");
CREATE INDEX "seller_forensic_events_action_createdAt_idx"
  ON "seller_forensic_events"("action", "createdAt");
CREATE INDEX "seller_forensic_events_entityType_entityId_idx"
  ON "seller_forensic_events"("entityType", "entityId");

ALTER TABLE "seller_forensic_events"
  ADD CONSTRAINT "seller_forensic_events_sellerId_fkey"
  FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- Existing live sellers: treat as APPROVED so catalog is not locked overnight.
UPDATE "sellers"
SET "verificationStatus" = 'APPROVED',
    "verifiedAt" = COALESCE("verifiedAt", CURRENT_TIMESTAMP)
WHERE "isActive" = true
  AND "suspendedAt" IS NULL
  AND "verificationStatus" = 'DRAFT';
