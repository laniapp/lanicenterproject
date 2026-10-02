#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
const p = new PrismaClient();
const total = await p.product.count({
  where: { fulfillmentMode: 'DROPSHIP', isAvailable: true },
});
const withExt = await p.product.count({
  where: {
    fulfillmentMode: 'DROPSHIP',
    isAvailable: true,
    sourceExternalId: { not: null },
  },
});
const withUrl = await p.product.count({
  where: {
    fulfillmentMode: 'DROPSHIP',
    isAvailable: true,
    NOT: { OR: [{ sourceUrl: null }, { sourceUrl: '' }] },
  },
});
const sample = await p.product.findMany({
  where: { nameEn: { contains: 'Galaxy Buds FE' } },
  take: 3,
  select: {
    id: true,
    nameEn: true,
    sourceUrl: true,
    sourceExternalId: true,
    image: true,
  },
});
const air = await p.product.findMany({
  where: { nameEn: { contains: 'AirPods Pro' } },
  take: 2,
  select: {
    nameEn: true,
    sourceUrl: true,
    sourceExternalId: true,
    image: true,
  },
});
console.log(JSON.stringify({ total, withExt, withUrl, sample, air }, null, 2));
await p.$disconnect();
