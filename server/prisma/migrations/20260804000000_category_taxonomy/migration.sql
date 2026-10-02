-- Category taxonomy + dynamic attributes (reference SQL).
-- Applied via Prisma db push; this file documents the intended shape.

-- categories already existed; added: slug, level, isLeaf
-- ALTER TABLE categories ADD COLUMN IF NOT EXISTS slug TEXT NOT NULL DEFAULT '';
-- ALTER TABLE categories ADD COLUMN IF NOT EXISTS level INTEGER NOT NULL DEFAULT 1;
-- ALTER TABLE categories ADD COLUMN IF NOT EXISTS "isLeaf" BOOLEAN NOT NULL DEFAULT true;
-- CREATE UNIQUE INDEX IF NOT EXISTS categories_sellerId_slug_key ON categories ("sellerId", slug);

CREATE TABLE IF NOT EXISTS category_closure (
  "ancestorId" TEXT NOT NULL,
  "descendantId" TEXT NOT NULL,
  depth INTEGER NOT NULL,
  PRIMARY KEY ("ancestorId", "descendantId")
);

CREATE TABLE IF NOT EXISTS category_attributes (
  id TEXT PRIMARY KEY,
  "categoryId" TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
  "attributeName" TEXT NOT NULL,
  "attributeType" TEXT NOT NULL,
  "isRequired" BOOLEAN NOT NULL DEFAULT false,
  options JSONB,
  "sortOrder" INTEGER NOT NULL DEFAULT 0,
  "createdAt" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP NOT NULL
);

CREATE TABLE IF NOT EXISTS product_attribute_values (
  "productId" TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  "attributeId" TEXT NOT NULL REFERENCES category_attributes(id) ON DELETE CASCADE,
  value JSONB NOT NULL,
  "createdAt" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP NOT NULL,
  PRIMARY KEY ("productId", "attributeId")
);

-- products.categoryId FK already added via Prisma
