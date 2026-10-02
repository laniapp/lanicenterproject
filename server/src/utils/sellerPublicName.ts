import type { AppLocale } from './requestLocale.js';

/** Public storefront names: Prisma `Seller.name` is typically Kurdish; settings `companyName` is often English. */
export function sellerPublicNames(
  map: Map<string, string>,
  sellerName: string,
  lang: AppLocale
): { name: string; nameEn: string; nameCkb: string; nameAr: string } {
  const prismaName = String(sellerName || '').trim();
  const nameEn = String(map.get('companyName') || '').trim() || prismaName;
  const nameCkb = String(map.get('companyNameCkb') || '').trim() || prismaName || nameEn;
  const nameAr = String(map.get('companyNameAr') || '').trim() || nameEn || prismaName;
  const name = lang === 'en' ? nameEn : lang === 'ar' ? nameAr : nameCkb;
  return { name, nameEn, nameCkb, nameAr };
}
