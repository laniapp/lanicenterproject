#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient();
const dash = '\u2014'; // em dash
const products = await prisma.product.findMany({
  where: { sourceExternalId: { startsWith: 'GAP-' } },
  select: { id: true, nameEn: true, nameCkb: true, nameAr: true },
});
let n = 0;
for (const p of products) {
  const nameEn = (p.nameEn || '').replaceAll(dash, '-');
  const nameCkb = (p.nameCkb || '').replaceAll(dash, '-');
  const nameAr = (p.nameAr || '').replaceAll(dash, '-');
  if (nameEn === p.nameEn && nameCkb === p.nameCkb && nameAr === (p.nameAr || '')) continue;
  await prisma.product.update({
    where: { id: p.id },
    data: { nameEn, nameCkb, nameAr },
  });
  n++;
}
console.log(JSON.stringify({ scanned: products.length, updated: n }));
await prisma.$disconnect();
