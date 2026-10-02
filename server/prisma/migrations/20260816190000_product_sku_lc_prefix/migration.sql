-- Force all product variant display IDs to LC-******** (8 hex).
-- Keep existing hex tails when already {PREFIX}-{8hex}; otherwise allocate new.

-- 1) Rows with PREFIX-XXXXXXXX hex → rewrite prefix to LC when different
UPDATE "product_variants" AS pv
SET "sku" = 'LC-' || upper(substring(pv."sku" from position('-' in pv."sku") + 1))
WHERE pv."sku" ~ '^[A-Za-z0-9_-]+-[0-9A-Fa-f]{8}$'
  AND left(pv."sku", 3) <> 'LC-';

-- 2) Remaining non-canonical SKUs → LC- + md5-derived 8 hex (collision-safe loop below via unique constraint retries in app; SQL uses id hex)
UPDATE "product_variants" AS pv
SET "sku" = 'LC-' || upper(substr(md5(pv."id"::text || coalesce(pv."sku", '')), 1, 8))
WHERE pv."sku" !~ '^LC-[0-9A-F]{8}$';

-- Resolve rare md5 collisions by appending counter from row number
WITH dups AS (
  SELECT "id", "sku",
    row_number() OVER (PARTITION BY "sku" ORDER BY "id") AS rn
  FROM "product_variants"
)
UPDATE "product_variants" AS pv
SET "sku" = 'LC-' || upper(substr(md5(pv."id"::text || dups.rn::text), 1, 8))
FROM dups
WHERE pv."id" = dups."id" AND dups.rn > 1;
