-- CreateTable
CREATE TABLE "support_desk_invites" (
    "id" TEXT NOT NULL,
    "tokenHash" TEXT NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "maxUses" INTEGER NOT NULL DEFAULT 5,
    "useCount" INTEGER NOT NULL DEFAULT 0,
    "label" TEXT,
    "createdByOperatorId" TEXT,
    "revokedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "support_desk_invites_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "support_desk_invites_tokenHash_key" ON "support_desk_invites"("tokenHash");

-- CreateIndex
CREATE INDEX "support_desk_invites_expiresAt_idx" ON "support_desk_invites"("expiresAt");

-- CreateIndex
CREATE INDEX "support_desk_invites_createdByOperatorId_idx" ON "support_desk_invites"("createdByOperatorId");

-- AddForeignKey
ALTER TABLE "support_desk_invites" ADD CONSTRAINT "support_desk_invites_createdByOperatorId_fkey" FOREIGN KEY ("createdByOperatorId") REFERENCES "platform_operators"("id") ON DELETE SET NULL ON UPDATE CASCADE;
