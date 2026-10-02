#!/usr/bin/env node
import fs from 'node:fs';
import { PrismaClient } from '@prisma/client';
import { resolveUploadAbsPath } from '../dist/utils/imageStore.js';

const prisma = new PrismaClient();
const products = await prisma.product.findMany({
  where: { isAvailable: true },
  select: {
    id: true,
    nameEn: true,
    image: true,
    fulfillmentMode: true,
    sourceStore: true,
    sourceUrl: true,
  },
});

const missing = [];
for (const p of products) {
  const img = String(p.image || '').trim();
  if (!img.startsWith('/uploads')) continue;
  const abs = resolveUploadAbsPath(img);
  if (!abs || !fs.existsSync(abs)) {
    missing.push({
      id: p.id,
      nameEn: p.nameEn,
      image: img,
      fulfillmentMode: p.fulfillmentMode,
      sourceStore: p.sourceStore,
      hasSourceUrl: !!p.sourceUrl,
    });
  }
}

const byMode = {};
for (const m of missing) {
  const k = `${m.fulfillmentMode || 'null'}:${m.sourceStore || 'null'}`;
  byMode[k] = (byMode[k] || 0) + 1;
}

console.log(
  JSON.stringify(
    {
      missingCount: missing.length,
      byMode,
      sample: missing.slice(0, 8),
    },
    null,
    2,
  ),
);
await prisma.$disconnect();
