-- Installer SSO links (download-only cookies)
CREATE TABLE IF NOT EXISTS "app_install_invites" (
    "id" TEXT NOT NULL,
    "tokenHash" TEXT NOT NULL,
    "audience" TEXT NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "maxUses" INTEGER NOT NULL DEFAULT 5,
    "useCount" INTEGER NOT NULL DEFAULT 0,
    "label" TEXT,
    "createdByOperatorId" TEXT,
    "revokedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "app_install_invites_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "app_install_invites_tokenHash_key" ON "app_install_invites"("tokenHash");
CREATE INDEX IF NOT EXISTS "app_install_invites_expiresAt_idx" ON "app_install_invites"("expiresAt");
CREATE INDEX IF NOT EXISTS "app_install_invites_audience_createdAt_idx" ON "app_install_invites"("audience", "createdAt");
CREATE INDEX IF NOT EXISTS "app_install_invites_createdByOperatorId_idx" ON "app_install_invites"("createdByOperatorId");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'app_install_invites_createdByOperatorId_fkey'
  ) THEN
    ALTER TABLE "app_install_invites"
      ADD CONSTRAINT "app_install_invites_createdByOperatorId_fkey"
      FOREIGN KEY ("createdByOperatorId") REFERENCES "platform_operators"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
