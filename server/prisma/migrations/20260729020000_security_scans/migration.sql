-- CreateTable
CREATE TABLE IF NOT EXISTS "security_scans" (
    "id" TEXT NOT NULL,
    "sellerId" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "target" TEXT NOT NULL,
    "score" INTEGER NOT NULL DEFAULT 0,
    "findings" JSONB NOT NULL,
    "meta" JSONB,
    "createdByStaffId" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "security_scans_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "security_scans_sellerId_createdAt_idx" ON "security_scans"("sellerId", "createdAt");
