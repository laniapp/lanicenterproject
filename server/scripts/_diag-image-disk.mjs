#!/usr/bin/env node
import { PrismaClient } from '@prisma/client';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const prisma = new PrismaClient();
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const local = await prisma.product.count({
  where: { isAvailable: true, image: { startsWith: '/uploads' } },
});
const amazon = await prisma.product.count({
  where: {
    isAvailable: true,
    OR: [
      { image: { contains: 'amazon.com' } },
      { image: { contains: 'media-amazon' } },
    ],
  },
});
const missing = [];
const sample = await prisma.product.findMany({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
  take: 20,
  select: { id: true, image: true, sourceUrl: true },
});
for (const p of sample) {
  if (!p.image?.startsWith('/uploads')) continue;
  const abs = path.join(root, 'public', p.image.replace(/^\//, ''));
  if (!fs.existsSync(abs)) missing.push(p.image);
}

console.log(
  JSON.stringify(
    {
      localPaths: local,
      amazonUrls: amazon,
      sampleMissingOnDisk: missing.length,
      sampleMissing: missing.slice(0, 5),
    },
    null,
    2,
  ),
);
await prisma.$disconnect();
