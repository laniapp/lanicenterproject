#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
const p = new PrismaClient();

const total = await p.product.count({ where: { isAvailable: true } });
const ds = await p.product.count({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
});
const withCost = await p.product.count({
  where: { isAvailable: true, sourceCostIqd: { not: null } },
});
const sample = await p.product.findMany({
  where: { fulfillmentMode: 'DROPSHIP', isAvailable: true },
  take: 5,
  select: {
    nameEn: true,
    nameCkb: true,
    nameAr: true,
    image: true,
    sourceCostIqd: true,
    salePrice: true,
  },
});
const sameName = sample.filter(
  (r) => r.nameEn === r.nameCkb && r.nameEn === r.nameAr,
).length;

console.log(
  JSON.stringify(
    {
      total,
      ds,
      withCost,
      sampleSameNameAllLocales: sameName,
      sample,
    },
    null,
    2,
  ),
);
await p.$disconnect();
