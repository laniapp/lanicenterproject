#!/usr/bin/env node
/** List available products where en === ckb === ar. */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const rows = await prisma.product.findMany({
  where: { isAvailable: true },
  select: {
    id: true,
    nameEn: true,
    nameCkb: true,
    nameAr: true,
    sourceStore: true,
    fulfillmentMode: true,
  },
});
const same = rows.filter((r) => {
  const en = String(r.nameEn || '').trim();
  const ckb = String(r.nameCkb || '').trim();
  const ar = String(r.nameAr || '').trim();
  return en && en === ckb && en === ar;
});
console.log(JSON.stringify({ count: same.length, sample: same }, null, 2));
await prisma.$disconnect();
process.exit(same.length ? 0 : 0);
