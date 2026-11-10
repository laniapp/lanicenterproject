-- CreateTable
CREATE TABLE "platform_operator_device_tokens" (
    "id" TEXT NOT NULL,
    "platformOperatorId" TEXT NOT NULL,
    "token" TEXT NOT NULL,
    "platform" TEXT NOT NULL DEFAULT 'unknown',
    "lang" TEXT NOT NULL DEFAULT 'ckb',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "platform_operator_device_tokens_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "platform_operator_device_tokens_token_key" ON "platform_operator_device_tokens"("token");

-- CreateIndex
CREATE INDEX "platform_operator_device_tokens_platformOperatorId_idx" ON "platform_operator_device_tokens"("platformOperatorId");

-- AddForeignKey
ALTER TABLE "platform_operator_device_tokens" ADD CONSTRAINT "platform_operator_device_tokens_platformOperatorId_fkey" FOREIGN KEY ("platformOperatorId") REFERENCES "platform_operators"("id") ON DELETE CASCADE ON UPDATE CASCADE;
