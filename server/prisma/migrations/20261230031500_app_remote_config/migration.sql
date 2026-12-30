-- Public API addresses the apps read on launch. The model was already in the schema.
CREATE TABLE IF NOT EXISTS "app_remote_config" (
    "key" TEXT NOT NULL,
    "value" TEXT NOT NULL,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "app_remote_config_pkey" PRIMARY KEY ("key")
);

ALTER TABLE "app_install_invites" ALTER COLUMN "updatedAt" DROP DEFAULT;
ALTER TABLE "seller_monetization_purchases" ALTER COLUMN "updatedAt" DROP DEFAULT;
ALTER TABLE "wallet_topups" ALTER COLUMN "updatedAt" DROP DEFAULT;
