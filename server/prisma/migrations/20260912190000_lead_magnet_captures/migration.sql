-- Lead magnet capture (Top-100 #5–9)
CREATE TABLE IF NOT EXISTS "lead_magnet_captures" (
    "id" TEXT NOT NULL,
    "slug" TEXT NOT NULL,
    "phoneHash" TEXT,
    "buyerId" TEXT,
    "source" TEXT,
    "creatorCode" TEXT,
    "locale" TEXT,
    "mode" TEXT,
    "deliveredAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "lead_magnet_captures_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "lead_magnet_captures_slug_createdAt_idx" ON "lead_magnet_captures"("slug", "createdAt");
CREATE INDEX IF NOT EXISTS "lead_magnet_captures_phoneHash_createdAt_idx" ON "lead_magnet_captures"("phoneHash", "createdAt");
CREATE INDEX IF NOT EXISTS "lead_magnet_captures_creatorCode_createdAt_idx" ON "lead_magnet_captures"("creatorCode", "createdAt");
