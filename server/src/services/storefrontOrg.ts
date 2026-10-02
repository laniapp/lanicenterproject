// File: server/src/services/storefrontOrg.ts
/** Resolve the single-tenant storefront organization (Lani Center) Seller.id. */
import { prisma } from '../db.js';
import { cacheService } from '../middleware/cache.js';

const CACHE_KEY = 'storefront:orgId';
const CACHE_TTL_MS = 5 * 60 * 1000;
/** Do not pin a miss for long — empty seller table during outage should recover quickly. */
const CACHE_MISS_TTL_MS = 15 * 1000;

export const resolveStorefrontOrgId = async (): Promise<string | null> => {
  const hit = cacheService.get<{ id: string | null }>(CACHE_KEY);
  if (hit) return hit.id;

  let id: string | null = null;
  const fromEnv = String(process.env.STOREFRONT_ORG_ID || '').trim();
  if (fromEnv) {
    const org = await prisma.seller.findFirst({
      where: { id: fromEnv, isActive: true },
      select: { id: true },
    });
    if (org) id = org.id;
  }

  if (!id) {
    const named = await prisma.seller.findFirst({
      where: {
        isActive: true,
        OR: [
          { name: { equals: 'Lani Center', mode: 'insensitive' } },
          { name: { contains: 'Lani', mode: 'insensitive' } },
        ],
      },
      select: { id: true },
      orderBy: { createdAt: 'asc' },
    });
    if (named) id = named.id;
  }

  if (!id) {
    const first = await prisma.seller.findFirst({
      where: { isActive: true },
      select: { id: true },
      orderBy: { createdAt: 'asc' },
    });
    id = first?.id || null;
  }

  // Recover from inactive Seller rows.
  if (!id) {
    const preferred = fromEnv || 'c2a05198-4f1c-4400-82f3-f627d3377f72';
    const inactive = await prisma.seller.findFirst({
      where: { id: preferred },
      select: { id: true, isActive: true },
    });
    if (inactive && !inactive.isActive) {
      await prisma.seller.update({
        where: { id: inactive.id },
        data: { isActive: true },
      });
      id = inactive.id;
    }
  }

  // Recover from product.sellerId when Seller row is missing.
  if (!id) {
    const fromProduct = await prisma.product.findFirst({
      where: { isAvailable: true, sellerId: { not: null } },
      select: { sellerId: true },
      orderBy: { updatedAt: 'desc' },
    });
    const sellerId = String(fromProduct?.sellerId || '').trim();
    if (sellerId) {
      const existing = await prisma.seller.findFirst({
        where: { id: sellerId },
        select: { id: true, isActive: true },
      });
      if (existing) {
        if (!existing.isActive) {
          await prisma.seller.update({
            where: { id: existing.id },
            data: { isActive: true },
          });
        }
        id = existing.id;
      } else {
        const created = await prisma.seller.create({
          data: {
            id: sellerId,
            name: 'Lani Center',
            phone: '+9647500000000',
            isActive: true,
          },
          select: { id: true },
        });
        id = created.id;
      }
    }
  }

  // Last resort: create canonical demo seller so storefront is not permanently dead.
  if (!id) {
    const preferred = fromEnv || 'c2a05198-4f1c-4400-82f3-f627d3377f72';
    try {
      const created = await prisma.seller.create({
        data: {
          id: preferred,
          name: 'Lani Center',
          phone: '+9647500000000',
          isActive: true,
        },
        select: { id: true },
      });
      id = created.id;
    } catch {
      const again = await prisma.seller.findFirst({
        where: { isActive: true },
        select: { id: true },
        orderBy: { createdAt: 'asc' },
      });
      id = again?.id || null;
    }
  }

  cacheService.set(CACHE_KEY, { id }, id ? CACHE_TTL_MS : CACHE_MISS_TTL_MS);
  return id;
};
