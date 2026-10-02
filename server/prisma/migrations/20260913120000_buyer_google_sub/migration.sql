ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "googleSub" TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS "buyers_googleSub_key" ON "buyers"("googleSub");
