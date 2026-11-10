-- Short public ids: one letter plus 4 characters. Still written once and locked.

CREATE OR REPLACE FUNCTION lani_short_public_id(prefix text, seed text)
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  raw text;
  i int;
  n int;
  out text := prefix;
BEGIN
  raw := md5(seed);
  FOR i IN 0..3 LOOP
    n := get_byte(decode(substr(raw, i * 2 + 1, 2), 'hex'), 0);
    out := out || substr(alphabet, (n % 32) + 1, 1);
  END LOOP;
  RETURN out;
END;
$$;

CREATE OR REPLACE FUNCTION lani_lock_public_id() RETURNS trigger AS $$
DECLARE
  candidate text;
  n int := 0;
  found int;
BEGIN
  IF TG_OP = 'UPDATE'
     AND OLD."publicId" IS NOT NULL
     AND char_length(OLD."publicId") <= 6 THEN
    NEW."publicId" := OLD."publicId";
    RETURN NEW;
  END IF;
  IF TG_OP = 'INSERT'
     AND NEW."publicId" IS NOT NULL
     AND char_length(NEW."publicId") BETWEEN 1 AND 6 THEN
    RETURN NEW;
  END IF;
  LOOP
    candidate := lani_short_public_id(
      TG_ARGV[0],
      NEW.id || CASE WHEN n = 0 THEN '' ELSE n::text END
    );
    EXECUTE format(
      'SELECT 1 FROM %I WHERE "publicId" = $1 AND id IS DISTINCT FROM $2 LIMIT 1',
      TG_TABLE_NAME
    )
    INTO found
    USING candidate, NEW.id;
    EXIT WHEN found IS NULL;
    n := n + 1;
    IF n > 30 THEN
      EXIT;
    END IF;
  END LOOP;
  NEW."publicId" := candidate;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

UPDATE "buyers" SET "publicId" = NULL WHERE "publicId" IS NULL OR char_length("publicId") > 6;
UPDATE "sellers" SET "publicId" = NULL WHERE "publicId" IS NULL OR char_length("publicId") > 6;
UPDATE "seller_staff" SET "publicId" = NULL WHERE "publicId" IS NULL OR char_length("publicId") > 6;
