-- Permanent public ids. Written once on insert, restored on any later update.

ALTER TABLE "buyers" ADD COLUMN IF NOT EXISTS "publicId" TEXT;
ALTER TABLE "sellers" ADD COLUMN IF NOT EXISTS "publicId" TEXT;
ALTER TABLE "seller_staff" ADD COLUMN IF NOT EXISTS "publicId" TEXT;

UPDATE "buyers"
SET "publicId" = 'B' || upper(substr(replace(id, '-', ''), 1, 12))
WHERE "publicId" IS NULL;

UPDATE "sellers"
SET "publicId" = 'S' || upper(substr(replace(id, '-', ''), 1, 12))
WHERE "publicId" IS NULL;

UPDATE "seller_staff"
SET "publicId" = 'P' || upper(substr(replace(id, '-', ''), 1, 12))
WHERE "publicId" IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS "buyers_publicId_key" ON "buyers"("publicId");
CREATE UNIQUE INDEX IF NOT EXISTS "sellers_publicId_key" ON "sellers"("publicId");
CREATE UNIQUE INDEX IF NOT EXISTS "seller_staff_publicId_key" ON "seller_staff"("publicId");

CREATE OR REPLACE FUNCTION lani_lock_public_id() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW."publicId" IS NULL OR btrim(NEW."publicId") = '' THEN
      NEW."publicId" := TG_ARGV[0] || upper(substr(replace(NEW.id, '-', ''), 1, 12));
    END IF;
  ELSE
    NEW."publicId" := OLD."publicId";
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS buyers_public_id ON "buyers";
CREATE TRIGGER buyers_public_id
BEFORE INSERT OR UPDATE ON "buyers"
FOR EACH ROW EXECUTE FUNCTION lani_lock_public_id('B');

DROP TRIGGER IF EXISTS sellers_public_id ON "sellers";
CREATE TRIGGER sellers_public_id
BEFORE INSERT OR UPDATE ON "sellers"
FOR EACH ROW EXECUTE FUNCTION lani_lock_public_id('S');

DROP TRIGGER IF EXISTS seller_staff_public_id ON "seller_staff";
CREATE TRIGGER seller_staff_public_id
BEFORE INSERT OR UPDATE ON "seller_staff"
FOR EACH ROW EXECUTE FUNCTION lani_lock_public_id('P');
