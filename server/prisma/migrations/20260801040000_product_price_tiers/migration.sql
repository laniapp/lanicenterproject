-- Shared MOQ price list (max 5) on Product + optional per-variant override.

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "priceTiers" JSONB;
ALTER TABLE "product_variants" ADD COLUMN IF NOT EXISTS "priceTiers" JSONB;

-- Backfill product tiers from first variant legacy prices + product MOQs.
-- Alias jsonb rows as `tier` — bare `x` is a record and breaks `->>`.
UPDATE "products" p
SET "priceTiers" = sub.tiers
FROM (
  SELECT
    v."productId",
    (
      SELECT jsonb_agg(t.tier ORDER BY (t.tier->>'moq')::int)
      FROM (
        SELECT jsonb_build_object('moq', 1, 'price', ROUND(COALESCE(v2."retailPrice", 0)::numeric, 0)) AS tier
        WHERE COALESCE(v2."retailPrice", 0) > 0
        UNION ALL
        SELECT jsonb_build_object(
          'moq', GREATEST(1, COALESCE(p2."wholesaleMoq", 1)),
          'price', ROUND(v2."wholesalePrice"::numeric, 0)
        ) AS tier
        WHERE v2."wholesalePrice" IS NOT NULL AND v2."wholesalePrice" > 0
        UNION ALL
        SELECT jsonb_build_object(
          'moq', GREATEST(1, COALESCE(p2."dividerMoq", 1)),
          'price', ROUND(v2."dividerPrice"::numeric, 0)
        ) AS tier
        WHERE v2."dividerPrice" IS NOT NULL AND v2."dividerPrice" > 0
      ) t
    ) AS tiers
  FROM "product_variants" v
  INNER JOIN LATERAL (
    SELECT * FROM "product_variants" vv WHERE vv."productId" = v."productId" ORDER BY vv."createdAt" ASC LIMIT 1
  ) v2 ON true
  INNER JOIN "products" p2 ON p2.id = v."productId"
  GROUP BY v."productId", v2."retailPrice", v2."wholesalePrice", v2."dividerPrice", p2."wholesaleMoq", p2."dividerMoq"
) sub
WHERE p.id = sub."productId"
  AND (p."priceTiers" IS NULL OR p."priceTiers" = 'null'::jsonb OR p."priceTiers" = '[]'::jsonb)
  AND sub.tiers IS NOT NULL;
