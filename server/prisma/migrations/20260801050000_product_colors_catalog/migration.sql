-- Global color catalog + per-product colorOptions JSON.

CREATE TABLE IF NOT EXISTS "product_colors" (
    "id" TEXT NOT NULL,
    "slug" TEXT NOT NULL,
    "nameEn" TEXT NOT NULL,
    "nameCkb" TEXT NOT NULL,
    "nameAr" TEXT NOT NULL,
    "hex" TEXT NOT NULL,
    "sortOrder" INTEGER NOT NULL DEFAULT 0,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "product_colors_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "product_colors_slug_key" ON "product_colors"("slug");
CREATE INDEX IF NOT EXISTS "product_colors_isActive_sortOrder_idx" ON "product_colors"("isActive", "sortOrder");

ALTER TABLE "products" ADD COLUMN IF NOT EXISTS "colorOptions" JSONB;

-- Seed common marketplace colors (idempotent).
INSERT INTO "product_colors" ("id", "slug", "nameEn", "nameCkb", "nameAr", "hex", "sortOrder", "isActive", "createdAt", "updatedAt")
VALUES
  (gen_random_uuid()::text, 'black', 'Black', 'ڕەش', 'أسود', '#111827', 10, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'white', 'White', 'سپی', 'أبيض', '#F8FAFC', 20, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'gray', 'Gray', 'خۆڵەمێشی', 'رمادي', '#6B7280', 30, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'charcoal', 'Charcoal', 'خەڵوزی', 'فحمي', '#374151', 40, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'silver', 'Silver', 'زیوی', 'فضي', '#C0C0C0', 50, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'red', 'Red', 'سور', 'أحمر', '#DC2626', 60, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'maroon', 'Maroon', 'مەرونی', 'كستنائي', '#7F1D1D', 70, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'burgundy', 'Burgundy', 'بۆرجەندی', 'عنابي', '#9F1239', 80, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'pink', 'Pink', 'پەمەیی', 'وردي', '#EC4899', 90, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'hot-pink', 'Hot Pink', 'پەمەیی گەش', 'وردي فاقع', '#DB2777', 100, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'coral', 'Coral', 'مەرجانی', 'مرجاني', '#F97066', 110, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'orange', 'Orange', 'پرتەقاڵی', 'برتقالي', '#F97316', 120, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'peach', 'Peach', 'هەڵوژەیی', 'خوخي', '#FDBA74', 130, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'yellow', 'Yellow', 'زەرد', 'أصفر', '#EAB308', 140, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'gold', 'Gold', 'زێڕین', 'ذهبي', '#D4A017', 150, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'mustard', 'Mustard', 'خەردەڵ', 'خردلي', '#CA8A04', 160, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'lime', 'Lime', 'لایم', 'ليموني', '#84CC16', 170, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'green', 'Green', 'سەوز', 'أخضر', '#16A34A', 180, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'olive', 'Olive', 'زەیتوونی', 'زيتوني', '#4D7C0F', 190, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'forest', 'Forest', 'دارستانی', 'غابي', '#166534', 200, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'mint', 'Mint', 'نعناع', 'نعناعي', '#6EE7B7', 210, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'teal', 'Teal', 'تێڵ', 'أزرق مخضر', '#0D9488', 220, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'cyan', 'Cyan', 'شین کاڵ', 'سماوي', '#06B6D4', 230, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'sky-blue', 'Sky Blue', 'ئاسمانی', 'أزرق سماوي', '#38BDF8', 240, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'blue', 'Blue', 'شین', 'أزرق', '#2563EB', 250, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'navy', 'Navy', 'شینی تۆخ', 'كحلي', '#1E3A8A', 260, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'royal-blue', 'Royal Blue', 'شینی شاهانە', 'أزرق ملكي', '#1D4ED8', 270, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'indigo', 'Indigo', 'ئەندێگۆ', 'نيلي', '#4338CA', 280, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'purple', 'Purple', 'مۆر', 'بنفسجي', '#7C3AED', 290, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'violet', 'Violet', 'وەنەوشەیی', 'بنفسجي فاتح', '#8B5CF6', 300, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'lavender', 'Lavender', 'لاڤێندەر', 'لافندر', '#C4B5FD', 310, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'magenta', 'Magenta', 'مەجێنتا', 'أرجواني وردي', '#D946EF', 320, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'brown', 'Brown', 'قاوەیی', 'بني', '#92400E', 330, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'chocolate', 'Chocolate', 'چۆکلێت', 'شوكلاتي', '#78350F', 340, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'tan', 'Tan', 'تۆخی کاڵ', 'قمحي', '#D2B48C', 350, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'beige', 'Beige', 'بێژ', 'بيج', '#D6C6A8', 360, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'khaki', 'Khaki', 'خاکی', 'كاكي', '#C4B28A', 370, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'cream', 'Cream', 'کرێم', 'كريمي', '#FEF3C7', 380, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'ivory', 'Ivory', 'عاجی', 'عاجي', '#FFFBEB', 390, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'off-white', 'Off White', 'سپی کاڵ', 'أبيض مائل', '#F5F5F4', 400, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'turquoise', 'Turquoise', 'تێرکواز', 'فيروزي', '#14B8A6', 410, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'aqua', 'Aqua', 'ئاوەیی', 'مائي', '#22D3EE', 420, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'rose', 'Rose', 'گوڵاوی', 'وردي وردي', '#FB7185', 430, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'wine', 'Wine', 'شەرابی', 'نبيذي', '#881337', 440, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'copper', 'Copper', 'مسین', 'نحاسي', '#B45309', 450, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'bronze', 'Bronze', 'بڕۆنزی', 'برonzي', '#A16207', 460, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'multicolor', 'Multicolor', 'فرەڕەنگ', 'متعدد الألوان', '#A855F7', 470, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'transparent', 'Transparent', 'شەفاف', 'شفاف', '#E5E7EB', 480, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
ON CONFLICT ("slug") DO UPDATE SET
  "nameEn" = EXCLUDED."nameEn",
  "nameCkb" = EXCLUDED."nameCkb",
  "nameAr" = EXCLUDED."nameAr",
  "hex" = EXCLUDED."hex",
  "sortOrder" = EXCLUDED."sortOrder",
  "isActive" = true,
  "updatedAt" = CURRENT_TIMESTAMP;

-- Backfill colorOptions from legacy colors string when empty.
UPDATE "products" p
SET "colorOptions" = sub.opts
FROM (
  SELECT
    p2.id AS product_id,
    (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'slug', lower(regexp_replace(trim(part), '[^a-zA-Z0-9]+', '-', 'g')),
        'nameEn', trim(part),
        'nameCkb', trim(part),
        'nameAr', trim(part),
        'hex', COALESCE(c."hex", '#6B7280')
      ) ORDER BY ord), '[]'::jsonb)
      FROM unnest(string_to_array(COALESCE(p2.colors, ''), ',')) WITH ORDINALITY AS t(part, ord)
      LEFT JOIN "product_colors" c
        ON c.slug = lower(regexp_replace(trim(part), '[^a-zA-Z0-9]+', '-', 'g'))
        OR lower(c."nameEn") = lower(trim(part))
      WHERE trim(part) <> ''
    ) AS opts
  FROM "products" p2
  WHERE p2.colors IS NOT NULL AND trim(p2.colors) <> ''
) sub
WHERE p.id = sub.product_id
  AND (p."colorOptions" IS NULL)
  AND sub.opts IS NOT NULL
  AND sub.opts <> '[]'::jsonb;
