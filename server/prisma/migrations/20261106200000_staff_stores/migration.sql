-- One supplier login can belong to more than one store.
CREATE TABLE IF NOT EXISTS "seller_staff_stores" (
  "id" TEXT NOT NULL,
  "sellerStaffId" TEXT NOT NULL,
  "sellerId" TEXT NOT NULL,
  "storeRole" TEXT NOT NULL DEFAULT 'STAFF',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "seller_staff_stores_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "seller_staff_stores_sellerStaffId_sellerId_key"
  ON "seller_staff_stores"("sellerStaffId", "sellerId");
CREATE INDEX IF NOT EXISTS "seller_staff_stores_sellerId_idx"
  ON "seller_staff_stores"("sellerId");

DO $$ BEGIN
  ALTER TABLE "seller_staff_stores"
    ADD CONSTRAINT "seller_staff_stores_sellerStaffId_fkey"
    FOREIGN KEY ("sellerStaffId") REFERENCES "seller_staff"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER TABLE "seller_staff_stores"
    ADD CONSTRAINT "seller_staff_stores_sellerId_fkey"
    FOREIGN KEY ("sellerId") REFERENCES "sellers"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

INSERT INTO "seller_staff_stores" ("id", "sellerStaffId", "sellerId", "storeRole")
SELECT gen_random_uuid()::text,
       s.id,
       s."sellerId",
       CASE WHEN s.role = 'SUPER_ADMIN' THEN 'OWNER' ELSE 'STAFF' END
FROM "seller_staff" s
WHERE s."sellerId" IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM "seller_staff_stores" m
    WHERE m."sellerStaffId" = s.id AND m."sellerId" = s."sellerId"
  );
