-- AlterTable
ALTER TABLE "app_install_invites" ADD COLUMN IF NOT EXISTS "artifact" TEXT NOT NULL DEFAULT 'android';
