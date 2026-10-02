-- Funnel events for marketplace instrumentation (Top-100 #1–4)
CREATE TABLE IF NOT EXISTS "funnel_events" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "sessionId" TEXT,
    "buyerId" TEXT,
    "source" TEXT,
    "utmSource" TEXT,
    "utmMedium" TEXT,
    "utmCampaign" TEXT,
    "creatorCode" TEXT,
    "sellerId" TEXT,
    "productId" TEXT,
    "categoryId" TEXT,
    "paymentMethod" TEXT,
    "locale" TEXT,
    "platform" TEXT,
    "appVersion" TEXT,
    "orderId" TEXT,
    "props" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "funnel_events_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "funnel_events_name_createdAt_idx" ON "funnel_events"("name", "createdAt");
CREATE INDEX IF NOT EXISTS "funnel_events_sessionId_createdAt_idx" ON "funnel_events"("sessionId", "createdAt");
CREATE INDEX IF NOT EXISTS "funnel_events_buyerId_createdAt_idx" ON "funnel_events"("buyerId", "createdAt");
CREATE INDEX IF NOT EXISTS "funnel_events_creatorCode_createdAt_idx" ON "funnel_events"("creatorCode", "createdAt");
CREATE INDEX IF NOT EXISTS "funnel_events_createdAt_idx" ON "funnel_events"("createdAt");
