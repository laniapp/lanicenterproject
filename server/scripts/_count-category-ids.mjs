#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
const p = new PrismaClient();
const nullCat = await p.product.count({
  where: { categoryId: null, isAvailable: true },
});
const withCat = await p.product.count({
  where: { categoryId: { not: null }, isAvailable: true },
});
console.log(JSON.stringify({ nullCat, withCat }, null, 2));
await p.$disconnect();
