-- OPS Services telemetry + inbox tickets (English operator text).
CREATE TABLE IF NOT EXISTS "ops_service_events" (
    "id" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "app" TEXT,
    "purpose" TEXT,
    "phoneMask" TEXT,
    "phoneHash" TEXT,
    "buyerId" TEXT,
    "sellerId" TEXT,
    "staffId" TEXT,
    "success" BOOLEAN NOT NULL DEFAULT false,
    "errorKey" TEXT,
    "channel" TEXT,
    "meta" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "ops_service_events_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "ops_service_events_createdAt_idx" ON "ops_service_events"("createdAt");
CREATE INDEX IF NOT EXISTS "ops_service_events_kind_createdAt_idx" ON "ops_service_events"("kind", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_service_events_phoneHash_createdAt_idx" ON "ops_service_events"("phoneHash", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_service_events_buyerId_createdAt_idx" ON "ops_service_events"("buyerId", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_service_events_sellerId_createdAt_idx" ON "ops_service_events"("sellerId", "createdAt");

CREATE TYPE "OpsTicketSource" AS ENUM ('BUYER', 'SUPPLIER', 'SYSTEM', 'OPERATOR');
CREATE TYPE "OpsTicketStatus" AS ENUM ('OPEN', 'TRIAGED', 'RESOLVED', 'CLOSED');

CREATE TABLE IF NOT EXISTS "ops_tickets" (
    "id" TEXT NOT NULL,
    "source" "OpsTicketSource" NOT NULL,
    "category" TEXT NOT NULL,
    "status" "OpsTicketStatus" NOT NULL DEFAULT 'OPEN',
    "title" TEXT NOT NULL,
    "summary" TEXT NOT NULL,
    "steps" TEXT,
    "originalText" TEXT,
    "originalLocale" TEXT,
    "buyerId" TEXT,
    "sellerId" TEXT,
    "staffId" TEXT,
    "phoneMask" TEXT,
    "phoneHash" TEXT,
    "appVersion" TEXT,
    "platform" TEXT,
    "deviceInfo" TEXT,
    "errorKey" TEXT,
    "breadcrumbs" JSONB,
    "attachmentMeta" JSONB,
    "assigneeId" TEXT,
    "resolvedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "ops_tickets_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "ops_tickets_status_createdAt_idx" ON "ops_tickets"("status", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_tickets_source_createdAt_idx" ON "ops_tickets"("source", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_tickets_category_createdAt_idx" ON "ops_tickets"("category", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_tickets_buyerId_createdAt_idx" ON "ops_tickets"("buyerId", "createdAt");
CREATE INDEX IF NOT EXISTS "ops_tickets_sellerId_createdAt_idx" ON "ops_tickets"("sellerId", "createdAt");
