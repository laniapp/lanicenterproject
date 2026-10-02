#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient();
const id = process.argv[2] || '6d2d4160-2bc7-4625-b711-a8d1af1d5f1d';
const p = await prisma.product.findUnique({
  where: { id },
  select: {
    id: true,
    nameEn: true,
    nameCkb: true,
    nameAr: true,
    category: true,
    brand: true,
    summary: true,
    searchDocument: true,
    sourceUrl: true,
    sourceExternalId: true,
  },
});
console.log(JSON.stringify(p, null, 2));
const hay = `${p?.nameEn} ${p?.nameCkb} ${p?.nameAr} ${p?.category} ${p?.brand} ${p?.summary} ${p?.searchDocument}`.toLowerCase();
for (const needle of ['phone', 'smartphone', 'iphone', 'موبایل', 'هاتف', 'جوال', 'تەلەفۆن']) {
  console.log('has', needle, hay.includes(needle.toLowerCase()));
}
await prisma.$disconnect();
