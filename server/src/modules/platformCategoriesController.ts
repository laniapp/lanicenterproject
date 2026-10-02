/**
 * Platform-owned category taxonomy CRUD (sellerId = null).
 * Sellers only GET the tree via /api/categories — never see other sellers' products here.
 */
import { Request, Response } from 'express';
import { prisma } from '../db.js';
import {
  CATEGORY_MAX_LEVEL,
  PLATFORM_CATEGORY_TENANT,
  platformCategoryWhere,
  ensurePlatformTaxonomy,
  uniqueCategorySlug,
  computeLevel,
  insertClosureForNewCategory,
  rebuildSellerClosure,
  refreshLeafFlags,
  recomputeLevelsUnder,
  mapCategoryPublic,
  buildCategoryTree,
  normalizeAttrType,
  mapAttributePublic,
  seedStandardCategoriesForSeller,
  listPlatformCategories
} from '../services/categoryTaxonomy.js';
import { localizeLabelCopy } from '../services/productI18n.js';

const requireStaffWrite = (req: Request, res: Response): boolean => {
  const actor = (req as any).PlatformOperator;
  const role = String(actor?.role || '');
  if (role !== 'OWNER' && role !== 'STAFF') {
    res.status(403).json({
      error: 'Platform staff access required to modify categories',
      errorKey: 'err_platform_staff_required'
    });
    return false;
  }
  return true;
};

/** Products linked to this category or any descendant (platform tree). */
async function countProductsInSubtree(categoryId: string): Promise<number> {
  const desc = await (prisma as any).categoryClosure.findMany({
    where: { ancestorId: categoryId },
    select: { descendantId: true }
  });
  const ids = new Set<string>([categoryId, ...desc.map((d: { descendantId: string }) => d.descendantId)]);
  const n = await (prisma as any).product.count({
    where: { categoryId: { in: [...ids] } }
  });
  return Number(n) || 0;
}

/** Direct child count for each platform category. */
async function childCountsByParent(): Promise<Map<string, number>> {
  const rows = await (prisma as any).category.groupBy({
    by: ['parentId'],
    where: { ...platformCategoryWhere, parentId: { not: null } },
    _count: { _all: true }
  });
  const map = new Map<string, number>();
  for (const r of rows) {
    if (r.parentId) map.set(r.parentId, Number(r._count?._all || 0));
  }
  return map;
}

/** Subtree product counts (direct + descendants) via closure depth > 0. */
async function productCountsByCategory(): Promise<Map<string, number>> {
  const grouped = await (prisma as any).product.groupBy({
    by: ['categoryId'],
    where: { categoryId: { not: null } },
    _count: { _all: true }
  });
  const direct = new Map<string, number>();
  for (const row of grouped) {
    const id = String(row.categoryId || '');
    if (!id) continue;
    direct.set(id, Number(row._count?._all || 0));
  }
  if (!direct.size) return new Map();

  const leafIds = [...direct.keys()];
  const closure = await (prisma as any).categoryClosure.findMany({
    where: { descendantId: { in: leafIds }, depth: { gt: 0 } },
    select: { ancestorId: true, descendantId: true }
  });
  const rolled = new Map<string, number>(direct);
  for (const row of closure) {
    const add = direct.get(row.descendantId) || 0;
    if (!add) continue;
    rolled.set(row.ancestorId, (rolled.get(row.ancestorId) || 0) + add);
  }
  return rolled;
}

function enrichCategoryRows(
  categories: any[],
  productCounts: Map<string, number>,
  childCounts: Map<string, number>
) {
  return categories.map((c) => {
    const pub = mapCategoryPublic(c);
    const productCount = productCounts.get(c.id) || 0;
    const childCount = childCounts.get(c.id) || 0;
    return {
      ...pub,
      productCount,
      childCount,
      isEmpty: productCount === 0,
      canDelete: productCount === 0
    };
  });
}

function buildEnrichedTree(flat: any[]): any[] {
  const byId = new Map<string, any>();
  for (const c of flat) {
    byId.set(c.id, { ...c, children: [] as any[] });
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
      String(a.name).localeCompare(String(b.name), undefined, { sensitivity: 'base' })
    );
    for (const n of nodes) sortRec(n.children);
  };
  sortRec(roots);
  return roots;
}

async function assertPlatformParentSafe(
  parentId: string,
  movingId?: string
): Promise<{ ok: true } | { ok: false; status: number; error: string; errorKey: string }> {
  let cursor: string | null = parentId;
  let depth = 1;
  const seen = new Set<string>();
  while (cursor) {
    if (movingId && cursor === movingId) {
      return {
        ok: false,
        status: 400,
        error: 'Cannot move a category under itself or its descendants',
        errorKey: 'err_category_cycle'
      };
    }
    if (seen.has(cursor)) {
      return {
        ok: false,
        status: 400,
        error: 'Category tree cycle detected',
        errorKey: 'err_category_cycle'
      };
    }
    seen.add(cursor);
    if (depth >= CATEGORY_MAX_LEVEL) {
      return {
        ok: false,
        status: 400,
        error: `Category nesting exceeds max depth (${CATEGORY_MAX_LEVEL})`,
        errorKey: 'err_category_max_depth'
      };
    }
    const row: { parentId: string | null } | null = await (prisma as any).category.findFirst({
      where: { id: cursor, ...platformCategoryWhere },
      select: { parentId: true }
    });
    if (!row) {
      return {
        ok: false,
        status: 400,
        error: 'Parent category not found',
        errorKey: 'err_parent_category_not_found'
      };
    }
    cursor = row.parentId || null;
    depth += 1;
  }
  return { ok: true };
}

function mergeLocalizedCategoryNames(
  source: string,
  current: { nameEn?: string; nameCkb?: string; nameAr?: string },
  loc: { nameEn: string; nameCkb: string; nameAr: string }
) {
  const src = String(source || '').trim();
  const fill = (raw: string | undefined, translated: string) => {
    const c = String(raw || '').trim();
    if (!c || c === src) return translated;
    return c;
  };
  return {
    nameEn: fill(current.nameEn, loc.nameEn),
    nameCkb: fill(current.nameCkb, loc.nameCkb),
    nameAr: fill(current.nameAr, loc.nameAr)
  };
}

function needsCategoryLocalize(name: string, nameEn: string, nameCkb: string, nameAr: string): boolean {
  const src = String(name || '').trim();
  if (!src) return false;
  const en = String(nameEn || '').trim();
  const ckb = String(nameCkb || '').trim();
  const ar = String(nameAr || '').trim();
  if (!en || !ckb || !ar) return true;
  // All three still equal the typed source → likely not translated yet.
  if (en === src && ckb === src && ar === src) return true;
  return false;
}

export class PlatformCategoriesController {
  /** Live translate a category label into en/ckb/ar (same engine as product names). */
  static async translate(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const name = String(
        req.body?.name || req.body?.label || req.body?.nameEn || req.body?.nameCkb || req.body?.nameAr || ''
      ).trim();
      if (!name) {
        return res.status(400).json({ error: 'Name is required', errorKey: 'err_name_required' });
      }
      const loc = await localizeLabelCopy(name);
      const merged = mergeLocalizedCategoryNames(
        name,
        {
          nameEn: req.body?.nameEn,
          nameCkb: req.body?.nameCkb,
          nameAr: req.body?.nameAr
        },
        loc
      );
      // When force=true, overwrite all three with fresh AI output.
      const force = req.body?.force === true || req.body?.force === 'true';
      res.json({
        status: 'ok',
        nameEn: force ? loc.nameEn : merged.nameEn,
        nameCkb: force ? loc.nameCkb : merged.nameCkb,
        nameAr: force ? loc.nameAr : merged.nameAr
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async list(req: Request, res: Response) {
    try {
      const categories = await listPlatformCategories();
      const asTree =
        String(req.query.tree || '') === '1' ||
        String(req.query.tree || '').toLowerCase() === 'true';
      const withStats =
        String(req.query.withStats || '') === '1' ||
        String(req.query.withStats || '').toLowerCase() === 'true' ||
        asTree;

      if (!withStats) {
        if (asTree) return res.json(buildCategoryTree(categories));
        return res.json(categories.map(mapCategoryPublic));
      }

      const [productCounts, childCounts] = await Promise.all([
        productCountsByCategory(),
        childCountsByParent()
      ]);
      const enriched = enrichCategoryRows(categories, productCounts, childCounts);
      if (asTree) return res.json(buildEnrichedTree(enriched));
      res.json(enriched);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async create(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const name = String(req.body?.name || req.body?.nameEn || req.body?.nameCkb || '').trim();
      const parentId = String(req.body?.parentId || '').trim() || null;
      if (!name) {
        return res.status(400).json({ error: 'Name is required', errorKey: 'err_name_required' });
      }
      if (parentId) {
        const parent = await (prisma as any).category.findFirst({
          where: { id: parentId, ...platformCategoryWhere }
        });
        if (!parent) {
          return res.status(400).json({
            error: 'Parent category not found',
            errorKey: 'err_parent_category_not_found'
          });
        }
        if (Number(parent.level || 1) >= CATEGORY_MAX_LEVEL) {
          return res.status(400).json({
            error: `Category nesting exceeds max depth (${CATEGORY_MAX_LEVEL})`,
            errorKey: 'err_category_max_depth'
          });
        }
        const safe = await assertPlatformParentSafe(parentId);
        if (!safe.ok) {
          return res.status(safe.status).json({ error: safe.error, errorKey: safe.errorKey });
        }
      }

      const level = await computeLevel(null, parentId);
      const slug = await uniqueCategorySlug(String(req.body?.slug || name).trim() || name);

      let nameEn = String(req.body?.nameEn || name).trim() || name;
      let nameCkb = String(req.body?.nameCkb || name).trim() || name;
      let nameAr = String(req.body?.nameAr || name).trim() || name;

      const skipAi = req.body?.skipAiLocalize === true || req.body?.skipAiLocalize === 'true';
      const forceAi = req.body?.forceAiLocalize === true || req.body?.forceAiLocalize === 'true';
      let localizing = false;
      if (!skipAi && (forceAi || needsCategoryLocalize(name, nameEn, nameCkb, nameAr))) {
        localizing = true;
        const loc = await localizeLabelCopy(name);
        const merged = forceAi
          ? { nameEn: loc.nameEn, nameCkb: loc.nameCkb, nameAr: loc.nameAr }
          : mergeLocalizedCategoryNames(name, { nameEn, nameCkb, nameAr }, loc);
        nameEn = merged.nameEn;
        nameCkb = merged.nameCkb;
        nameAr = merged.nameAr;
      }

      const category = await prisma.$transaction(async (tx) => {
        const created = await (tx as any).category.create({
          data: {
            nameEn,
            nameCkb,
            nameAr,
            slug,
            level,
            isLeaf: true,
            parentId,
            sellerId: PLATFORM_CATEGORY_TENANT
          }
        });
        await insertClosureForNewCategory(tx, created.id, parentId);
        if (parentId) {
          await refreshLeafFlags(tx, PLATFORM_CATEGORY_TENANT, [parentId]);
        }
        return created;
      });

      res.json({
        status: 'ok',
        category: { ...mapCategoryPublic(category), name: nameCkb || nameEn || name },
        localizing
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async update(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const { id } = req.params;
      const name = String(req.body?.name || req.body?.nameEn || req.body?.nameCkb || '').trim();
      const hasParentId = Object.prototype.hasOwnProperty.call(req.body || {}, 'parentId');
      const parentIdRaw = hasParentId
        ? String(req.body?.parentId || '').trim() || null
        : undefined;

      if (!name) {
        return res.status(400).json({ error: 'Name is required', errorKey: 'err_name_required' });
      }

      const existing = await (prisma as any).category.findFirst({
        where: { id, ...platformCategoryWhere },
        select: { id: true, parentId: true }
      });
      if (!existing) {
        return res.status(404).json({
          error: 'Category not found.',
          errorKey: 'err_category_not_found'
        });
      }

      if (parentIdRaw === id) {
        return res.status(400).json({
          error: 'Category cannot be its own parent',
          errorKey: 'err_category_own_parent'
        });
      }

      if (parentIdRaw) {
        const parent = await (prisma as any).category.findFirst({
          where: { id: parentIdRaw, ...platformCategoryWhere }
        });
        if (!parent) {
          return res.status(400).json({
            error: 'Parent category not found',
            errorKey: 'err_parent_category_not_found'
          });
        }
        const safe = await assertPlatformParentSafe(parentIdRaw, id);
        if (!safe.ok) {
          return res.status(safe.status).json({ error: safe.error, errorKey: safe.errorKey });
        }
      }

      const data: Record<string, unknown> = {};
      const body = req.body || {};
      const hasEn = Object.prototype.hasOwnProperty.call(body, 'nameEn');
      const hasCkb = Object.prototype.hasOwnProperty.call(body, 'nameCkb');
      const hasAr = Object.prototype.hasOwnProperty.call(body, 'nameAr');
      let nameEn = hasEn ? String(body.nameEn || '').trim() || name : undefined;
      let nameCkb = hasCkb ? String(body.nameCkb || '').trim() || name : undefined;
      let nameAr = hasAr ? String(body.nameAr || '').trim() || name : undefined;
      if (!hasEn && !hasCkb && !hasAr) {
        nameEn = name;
        nameCkb = name;
        nameAr = name;
      }

      const skipAi = body.skipAiLocalize === true || body.skipAiLocalize === 'true';
      const forceAi = body.forceAiLocalize === true || body.forceAiLocalize === 'true';
      const resolvedEn = nameEn ?? name;
      const resolvedCkb = nameCkb ?? name;
      const resolvedAr = nameAr ?? name;
      if (!skipAi && (forceAi || needsCategoryLocalize(name, resolvedEn, resolvedCkb, resolvedAr))) {
        const loc = await localizeLabelCopy(name);
        const merged = forceAi
          ? { nameEn: loc.nameEn, nameCkb: loc.nameCkb, nameAr: loc.nameAr }
          : mergeLocalizedCategoryNames(
              name,
              { nameEn: resolvedEn, nameCkb: resolvedCkb, nameAr: resolvedAr },
              loc
            );
        nameEn = merged.nameEn;
        nameCkb = merged.nameCkb;
        nameAr = merged.nameAr;
      }

      if (nameEn !== undefined) data.nameEn = nameEn;
      if (nameCkb !== undefined) data.nameCkb = nameCkb;
      if (nameAr !== undefined) data.nameAr = nameAr;
      if (hasParentId) data.parentId = parentIdRaw;
      if (Object.prototype.hasOwnProperty.call(body, 'slug') && String(body.slug || '').trim()) {
        data.slug = await uniqueCategorySlug(String(body.slug).trim(), id);
      }

      const oldParentId = existing.parentId || null;
      const parentChanged = hasParentId && parentIdRaw !== oldParentId;

      await prisma.$transaction(async (tx) => {
        await (tx as any).category.updateMany({
          where: { id, ...platformCategoryWhere },
          data
        });
        if (parentChanged) {
          await recomputeLevelsUnder(tx, PLATFORM_CATEGORY_TENANT, id);
          await rebuildSellerClosure(PLATFORM_CATEGORY_TENANT, tx);
          await refreshLeafFlags(
            tx,
            PLATFORM_CATEGORY_TENANT,
            [id, oldParentId, parentIdRaw].filter(Boolean) as string[]
          );
        }
      });

      const category = await (prisma as any).category.findFirst({
        where: { id, ...platformCategoryWhere }
      });
      res.json({ status: 'ok', category: { ...mapCategoryPublic(category), name } });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async remove(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const { id } = req.params;
      const existing = await (prisma as any).category.findFirst({
        where: { id, ...platformCategoryWhere },
        select: { id: true, parentId: true }
      });
      if (!existing) {
        return res.status(404).json({
          error: 'Category not found.',
          errorKey: 'err_category_not_found'
        });
      }

      const productCount = await countProductsInSubtree(id);
      if (productCount > 0) {
        return res.status(400).json({
          error: `Cannot delete: ${productCount} product(s) still use this category or its children. Only empty categories can be removed.`,
          errorKey: 'err_category_not_empty',
          productCount
        });
      }

      const parentId = existing.parentId || null;

      const purge = async (categoryId: string) => {
        const kids = await (prisma as any).category.findMany({
          where: { parentId: categoryId, ...platformCategoryWhere },
          select: { id: true }
        });
        for (const kid of kids) await purge(kid.id);
        await (prisma as any).category.deleteMany({
          where: { id: categoryId, ...platformCategoryWhere }
        });
      };

      await purge(id);
      if (parentId) {
        await refreshLeafFlags(prisma, PLATFORM_CATEGORY_TENANT, [parentId]);
      }
      res.json({ status: 'ok' });
    } catch (err: any) {
      const msg = String(err?.message || '');
      if (/foreign key|Restrict|P2003/i.test(msg)) {
        return res.status(400).json({
          error: 'Cannot delete this category while it is still linked.',
          errorKey: 'err_category_in_use'
        });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async seedStandard(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      await ensurePlatformTaxonomy();
      const result = await seedStandardCategoriesForSeller(null);
      const categories = await listPlatformCategories();
      res.json({
        status: 'ok',
        created: result.created,
        skipped: result.skipped,
        total: categories.length,
        categories: categories.map(mapCategoryPublic)
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listAttributes(req: Request, res: Response) {
    try {
      const categoryId = String(req.params.id || '').trim();
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      const attrs = await (prisma as any).categoryAttribute.findMany({
        where: { categoryId },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }]
      });
      res.json(attrs.map(mapAttributePublic));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createAttribute(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const categoryId = String(req.params.id || '').trim();
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true, isLeaf: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      if (!category.isLeaf) {
        return res.status(400).json({
          error: 'Attributes can only be defined on leaf categories.',
          errorKey: 'err_category_not_leaf'
        });
      }
      const attributeName = String(req.body?.attributeName || req.body?.name || '').trim();
      const attributeType = normalizeAttrType(req.body?.attributeType || req.body?.type);
      if (!attributeName) {
        return res.status(400).json({ error: 'attributeName is required', errorKey: 'err_attr_name_required' });
      }
      if (!attributeType) {
        return res.status(400).json({
          error: 'attributeType must be select, multiselect, number, or text',
          errorKey: 'err_attr_type_invalid'
        });
      }
      const attr = await (prisma as any).categoryAttribute.create({
        data: {
          categoryId,
          attributeName,
          attributeType,
          isRequired: req.body?.isRequired === true || req.body?.isRequired === 'true',
          options: req.body?.options == null ? null : req.body.options,
          sortOrder: Number(req.body?.sortOrder) || 0
        }
      });
      res.json({ status: 'ok', attribute: mapAttributePublic(attr) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async updateAttribute(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const categoryId = String(req.params.id || '').trim();
      const attrId = String(req.params.attrId || '').trim();
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      const existing = await (prisma as any).categoryAttribute.findFirst({
        where: { id: attrId, categoryId }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Attribute not found.', errorKey: 'err_attr_not_found' });
      }
      const data: Record<string, unknown> = {};
      if (
        Object.prototype.hasOwnProperty.call(req.body || {}, 'attributeName') ||
        Object.prototype.hasOwnProperty.call(req.body || {}, 'name')
      ) {
        data.attributeName = String(req.body?.attributeName || req.body?.name || '').trim();
      }
      if (
        Object.prototype.hasOwnProperty.call(req.body || {}, 'attributeType') ||
        Object.prototype.hasOwnProperty.call(req.body || {}, 'type')
      ) {
        const t = normalizeAttrType(req.body?.attributeType || req.body?.type);
        if (!t) {
          return res.status(400).json({
            error: 'attributeType must be select, multiselect, number, or text',
            errorKey: 'err_attr_type_invalid'
          });
        }
        data.attributeType = t;
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'isRequired')) {
        data.isRequired = req.body.isRequired === true || req.body.isRequired === 'true';
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'options')) {
        data.options = req.body.options;
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'sortOrder')) {
        data.sortOrder = Number(req.body.sortOrder) || 0;
      }
      const attr = await (prisma as any).categoryAttribute.update({
        where: { id: attrId },
        data
      });
      res.json({ status: 'ok', attribute: mapAttributePublic(attr) });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteAttribute(req: Request, res: Response) {
    try {
      if (!requireStaffWrite(req, res)) return;
      const categoryId = String(req.params.id || '').trim();
      const attrId = String(req.params.attrId || '').trim();
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      const result = await (prisma as any).categoryAttribute.deleteMany({
        where: { id: attrId, categoryId }
      });
      if (!result?.count) {
        return res.status(404).json({ error: 'Attribute not found.', errorKey: 'err_attr_not_found' });
      }
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
