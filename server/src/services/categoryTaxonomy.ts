/**
 * Category taxonomy: parent tree + closure table + leaf attribute helpers.
 */
import { Prisma } from '@prisma/client';
import { prisma } from '../db.js';

export const CATEGORY_MAX_LEVEL = 4;

/** Platform-owned shared taxonomy rows use sellerId = null. */
export const PLATFORM_CATEGORY_TENANT = null as string | null;

export const platformCategoryWhere = { sellerId: PLATFORM_CATEGORY_TENANT } as const;

export type AttrType = 'select' | 'multiselect' | 'number' | 'text';

export function slugifyCategory(raw: string): string {
  const base = String(raw || '')
    .trim()
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9\u0600-\u06ff\u0750-\u077f]+/gi, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 80);
  return base || `cat-${Date.now().toString(36)}`;
}

export async function uniqueCategorySlug(
  desired: string,
  excludeId?: string,
  _sellerIdIgnored?: string | null
): Promise<string> {
  let slug = slugifyCategory(desired);
  for (let i = 0; i < 40; i++) {
    const candidate = i === 0 ? slug : `${slug}-${i + 1}`;
    const existing = await (prisma as any).category.findFirst({
      where: {
        slug: candidate,
        ...(excludeId ? { id: { not: excludeId } } : {})
      },
      select: { id: true }
    });
    if (!existing) return candidate;
  }
  return `${slug}-${Date.now().toString(36)}`;
}

export async function computeLevel(
  _sellerId: string | null,
  parentId: string | null
): Promise<number> {
  if (!parentId) return 1;
  const parent = await (prisma as any).category.findFirst({
    where: { id: parentId, ...platformCategoryWhere },
    select: { level: true }
  });
  if (!parent) return 1;
  return Math.min(CATEGORY_MAX_LEVEL, Number(parent.level || 1) + 1);
}

/** Insert self-row + ancestor rows for a newly created category. */
export async function insertClosureForNewCategory(
  tx: any,
  categoryId: string,
  parentId: string | null
): Promise<void> {
  const rows: { ancestorId: string; descendantId: string; depth: number }[] = [
    { ancestorId: categoryId, descendantId: categoryId, depth: 0 }
  ];
  if (parentId) {
    const ancestors = await tx.categoryClosure.findMany({
      where: { descendantId: parentId },
      select: { ancestorId: true, depth: true }
    });
    for (const a of ancestors) {
      rows.push({
        ancestorId: a.ancestorId,
        descendantId: categoryId,
        depth: Number(a.depth) + 1
      });
    }
  }
  await tx.categoryClosure.createMany({ data: rows, skipDuplicates: true });
}

/** Full rebuild of closure rows for one seller (small trees — reliable). */
export async function rebuildSellerClosure(sellerId: string | null = null, tx?: any): Promise<void> {
  const db = tx || prisma;
  const cats = await db.category.findMany({
    where: { sellerId },
    select: { id: true, parentId: true, level: true }
  });
  const ids = cats.map((c: any) => c.id as string);
  if (ids.length) {
    await db.categoryClosure.deleteMany({
      where: {
        OR: [{ ancestorId: { in: ids } }, { descendantId: { in: ids } }]
      }
    });
  }
  const sorted = [...cats].sort(
    (a: any, b: any) => Number(a.level || 1) - Number(b.level || 1)
  );
  for (const c of sorted) {
    await insertClosureForNewCategory(db, c.id, c.parentId || null);
  }
}

export async function refreshLeafFlags(
  tx: any,
  sellerId: string | null,
  categoryIds: string[]
): Promise<void> {
  const unique = [...new Set(categoryIds.filter(Boolean))];
  for (const id of unique) {
    const childCount = await tx.category.count({
      where: { sellerId, parentId: id }
    });
    await tx.category.update({
      where: { id },
      data: { isLeaf: childCount === 0 }
    });
  }
}

/** After adding/removing a child, bump descendant levels under a moved node. */
export async function recomputeLevelsUnder(
  tx: any,
  sellerId: string | null,
  rootId: string
): Promise<void> {
  const queue: string[] = [rootId];
  while (queue.length) {
    const id = queue.shift()!;
    const node = await tx.category.findFirst({
      where: { id, sellerId },
      select: { id: true, parentId: true }
    });
    if (!node) continue;
    let level = 1;
    if (node.parentId) {
      const parent = await tx.category.findFirst({
        where: { id: node.parentId, sellerId },
        select: { level: true }
      });
      level = Math.min(CATEGORY_MAX_LEVEL, Number(parent?.level || 1) + 1);
    }
    await tx.category.update({ where: { id }, data: { level } });
    const kids = await tx.category.findMany({
      where: { sellerId, parentId: id },
      select: { id: true }
    });
    for (const k of kids) queue.push(k.id);
  }
}

export function mapCategoryPublic(c: any) {
  return {
    id: c.id,
    name: c.nameCkb || c.nameEn || c.nameAr || c.slug,
    nameEn: c.nameEn,
    nameCkb: c.nameCkb,
    nameAr: c.nameAr,
    slug: c.slug,
    level: c.level,
    isLeaf: Boolean(c.isLeaf),
    parentId: c.parentId || null,
    sellerId: c.sellerId,
    createdAt: c.createdAt,
    updatedAt: c.updatedAt
  };
}

/**
 * Categories (and their ancestors) that have ≥1 available product in-subtree.
 * Empty standard leaves stay hidden on the storefront until a product is added.
 */
/**
 * @param productSellerId When set, only that seller's products count (supplier badges).
 *                        When null/omitted, any available product counts (storefront hide-empty).
 */
export async function filterCategoriesWithProducts(
  productSellerId: string | null | undefined,
  categories: any[],
  lane?: 'PUBLIC' | 'TEST'
): Promise<any[]> {
  if (!categories.length) return [];

  const byId = new Map(categories.map((c) => [c.id, c]));
  const populated = new Set<string>();

  const { productLaneAnd } = await import('./dataLane.js');
  const products = await (prisma as any).product.findMany({
    where: {
      isAvailable: true,
      ...(productSellerId
        ? { sellerId: productSellerId }
        : { AND: [productLaneAnd(lane === 'TEST' ? 'TEST' : 'PUBLIC')] })
    },
    select: { categoryId: true, category: true }
  });

  for (const p of products) {
    if (p.categoryId && byId.has(p.categoryId)) {
      populated.add(p.categoryId);
    }
    const nameKey = String(p.category || '')
      .trim()
      .toLowerCase();
    if (!nameKey) continue;
    for (const c of categories) {
      const names = [c.nameEn, c.nameCkb, c.nameAr, c.slug]
        .map((n) => String(n || '').trim().toLowerCase())
        .filter(Boolean);
      if (names.includes(nameKey)) populated.add(c.id);
    }
  }

  if (!populated.size) return [];

  // Include all ancestors so parents of stocked leaves remain browsable.
  const visible = new Set<string>(populated);
  const closure = await (prisma as any).categoryClosure.findMany({
    where: { descendantId: { in: [...populated] } },
    select: { ancestorId: true }
  });
  for (const row of closure) {
    if (byId.has(row.ancestorId)) visible.add(row.ancestorId);
  }

  // Parent walk fallback if closure incomplete
  for (const id of [...populated]) {
    let cursor = byId.get(id);
    while (cursor?.parentId) {
      visible.add(cursor.parentId);
      cursor = byId.get(cursor.parentId);
    }
  }

  return categories.filter((c) => visible.has(c.id));
}

/**
 * Idempotently insert the standard taxonomy under a seller (by slug).
 * Returns counts of created / skipped nodes.
 */
export async function seedStandardCategoriesForSeller(
  _sellerId?: string | null
): Promise<{ created: number; skipped: number }> {
  const { STANDARD_CATEGORY_TREE } = await import('../data/standardCategories.js');
  let created = 0;
  let skipped = 0;
  const sellerId = PLATFORM_CATEGORY_TENANT;

  async function upsertNode(
    node: {
      slug: string;
      nameEn: string;
      nameCkb: string;
      nameAr: string;
      children?: any[];
    },
    parentId: string | null,
    level: number
  ): Promise<string> {
    const existing = await (prisma as any).category.findFirst({
      where: { sellerId, slug: node.slug },
      select: { id: true }
    });
    if (existing) {
      skipped += 1;
      const kids = node.children || [];
      for (const child of kids) {
        await upsertNode(child, existing.id, Math.min(CATEGORY_MAX_LEVEL, level + 1));
      }
      return existing.id;
    }

    const row = await prisma.$transaction(async (tx) => {
      const cat = await (tx as any).category.create({
        data: {
          sellerId,
          slug: node.slug,
          nameEn: node.nameEn,
          nameCkb: node.nameCkb,
          nameAr: node.nameAr,
          parentId,
          level,
          isLeaf: !(node.children && node.children.length)
        }
      });
      await insertClosureForNewCategory(tx, cat.id, parentId);
      if (parentId) {
        await refreshLeafFlags(tx, sellerId, [parentId]);
      }
      return cat;
    });
    created += 1;

    for (const child of node.children || []) {
      await upsertNode(child, row.id, Math.min(CATEGORY_MAX_LEVEL, level + 1));
    }
    return row.id;
  }

  for (const root of STANDARD_CATEGORY_TREE) {
    await upsertNode(root, null, 1);
  }

  await rebuildSellerClosure(sellerId);
  // Refresh all leaf flags
  const all = await (prisma as any).category.findMany({
    where: { sellerId },
    select: { id: true, parentId: true }
  });
  const parents = [...new Set(all.map((c: any) => c.parentId).filter(Boolean))];
  if (parents.length) {
    await refreshLeafFlags(prisma, sellerId, parents as string[]);
  }
  const leafIds = all
    .filter((c: any) => !all.some((x: any) => x.parentId === c.id))
    .map((c: any) => c.id);
  if (leafIds.length) {
    await (prisma as any).category.updateMany({
      where: { id: { in: leafIds } },
      data: { isLeaf: true }
    });
  }

  return { created, skipped };
}

export function buildCategoryTree(flat: any[]): any[] {
  const byId = new Map<string, any>();
  for (const c of flat) {
    byId.set(c.id, { ...mapCategoryPublic(c), children: [] as any[] });
  }
  const roots: any[] = [];
  for (const node of byId.values()) {
    if (node.parentId && byId.has(node.parentId)) {
      byId.get(node.parentId).children.push(node);
    } else {
      roots.push(node);
    }
  }
  const sortRec = (nodes: any[]) => {
    nodes.sort((a, b) =>
      String(a.name).localeCompare(String(b.name), undefined, {
        sensitivity: 'base'
      })
    );
    for (const n of nodes) sortRec(n.children);
  };
  sortRec(roots);
  return roots;
}

export function normalizeAttrType(raw: unknown): AttrType | null {
  const t = String(raw || '')
    .trim()
    .toLowerCase();
  if (t === 'select' || t === 'multiselect' || t === 'number' || t === 'text') {
    return t;
  }
  return null;
}

export function mapAttributePublic(a: any) {
  return {
    id: a.id,
    categoryId: a.categoryId,
    attributeName: a.attributeName,
    attributeType: a.attributeType,
    isRequired: Boolean(a.isRequired),
    options: a.options ?? null,
    sortOrder: a.sortOrder ?? 0,
    createdAt: a.createdAt,
    updatedAt: a.updatedAt
  };
}

/** Cast incoming attribute value to a JSON-safe Prisma.InputJsonValue. */
export function toJsonAttributeValue(value: unknown): Prisma.InputJsonValue {
  if (value === null || value === undefined) {
    return '' as Prisma.InputJsonValue;
  }
  if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') {
    return value as Prisma.InputJsonValue;
  }
  if (Array.isArray(value)) {
    return value.map((v) =>
      typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' ? v : String(v)
    ) as Prisma.InputJsonValue;
  }
  if (typeof value === 'object') {
    return JSON.parse(JSON.stringify(value)) as Prisma.InputJsonValue;
  }
  return String(value) as Prisma.InputJsonValue;
}

/**
 * Validate + prepare attribute rows for a leaf category.
 */
export async function prepareProductAttributeRows(
  sellerId: string,
  categoryId: string,
  attributes: Array<{ attribute_id?: string; attributeId?: string; value?: unknown }>
): Promise<
  | { ok: true; rows: { attributeId: string; value: Prisma.InputJsonValue }[]; categoryName: string }
  | { ok: false; status: number; error: string; errorKey: string }
> {
  // Isolation: category defs are platform-owned; sellerId arg is unused for lookup.
  void sellerId;
  const category = await (prisma as any).category.findFirst({
    where: { id: categoryId, ...platformCategoryWhere },
    select: {
      id: true,
      isLeaf: true,
      nameEn: true,
      nameCkb: true,
      nameAr: true
    }
  });
  if (!category) {
    return {
      ok: false,
      status: 400,
      error: 'Category not found.',
      errorKey: 'err_category_not_found'
    };
  }
  if (!category.isLeaf) {
    return {
      ok: false,
      status: 400,
      error: 'Products must be linked to a leaf category.',
      errorKey: 'err_category_not_leaf'
    };
  }

  const defs = await (prisma as any).categoryAttribute.findMany({
    where: { categoryId },
    orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }]
  });
  const byId = new Map<string, any>(defs.map((d: any) => [d.id, d]));
  const incoming = new Map<string, unknown>();
  for (const row of attributes || []) {
    const id = String(row.attribute_id || row.attributeId || '').trim();
    if (!id) continue;
    incoming.set(id, row.value);
  }

  for (const def of defs) {
    if (!def.isRequired) continue;
    if (!incoming.has(def.id)) {
      return {
        ok: false,
        status: 400,
        error: `Missing required attribute: ${def.attributeName}`,
        errorKey: 'err_attr_required'
      };
    }
    const v = incoming.get(def.id);
    if (v === null || v === undefined || v === '' || (Array.isArray(v) && v.length === 0)) {
      return {
        ok: false,
        status: 400,
        error: `Missing required attribute: ${def.attributeName}`,
        errorKey: 'err_attr_required'
      };
    }
  }

  const rows: { attributeId: string; value: Prisma.InputJsonValue }[] = [];
  for (const [attrId, value] of incoming.entries()) {
    const def = byId.get(attrId);
    if (!def) {
      return {
        ok: false,
        status: 400,
        error: `Attribute ${attrId} does not belong to this category.`,
        errorKey: 'err_attr_mismatch'
      };
    }
    rows.push({ attributeId: attrId, value: toJsonAttributeValue(value) });
  }

  const categoryName =
    category.nameCkb || category.nameEn || category.nameAr || 'General';
  return { ok: true, rows, categoryName };
}

/** Backfill slug/level/isLeaf/closure for existing seller categories (idempotent). */
export async function backfillSellerTaxonomy(sellerId: string | null = null): Promise<void> {
  const cats = await (prisma as any).category.findMany({
    where: { sellerId },
    select: { id: true, parentId: true, nameEn: true, nameCkb: true, slug: true }
  });
  if (!cats.length) return;

  const byId = new Map<string, any>(cats.map((c: any) => [c.id, c]));
  const levelOf = (id: string, guard = 0): number => {
    if (guard > 20) return 1;
    const c = byId.get(id);
    if (!c?.parentId) return 1;
    return Math.min(CATEGORY_MAX_LEVEL, levelOf(c.parentId, guard + 1) + 1);
  };

  for (const c of cats) {
    const slug =
      c.slug && String(c.slug).trim()
        ? c.slug
        : await uniqueCategorySlug(c.nameEn || c.nameCkb || c.id, c.id);
    const childCount = cats.filter((x: any) => x.parentId === c.id).length;
    await (prisma as any).category.update({
      where: { id: c.id },
      data: {
        slug,
        level: levelOf(c.id),
        isLeaf: childCount === 0
      }
    });
  }

  await rebuildSellerClosure(sellerId);
}

const _backfilled = new Set<string>();

/** Ensure seller taxonomy is consistent once per process (lazy). */
export async function ensureSellerTaxonomy(sellerId?: string | null): Promise<void> {
  const key = sellerId === undefined || sellerId === null ? '__platform__' : sellerId;
  if (_backfilled.has(key)) return;
  await backfillSellerTaxonomy(sellerId === undefined ? null : sellerId);
  _backfilled.add(key);
}

export async function ensurePlatformTaxonomy(): Promise<void> {
  await ensureSellerTaxonomy(null);
}

export async function listPlatformCategories() {
  await ensurePlatformTaxonomy();
  return (prisma as any).category.findMany({
    where: platformCategoryWhere,
    orderBy: [{ level: 'asc' }, { createdAt: 'asc' }]
  });
}
