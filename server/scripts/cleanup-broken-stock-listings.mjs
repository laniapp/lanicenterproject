#!/usr/bin/env node
/**
 * Hide legacy STOCK demo rows whose /uploads files are missing on disk.
 * Keeps the dropship catalog (5024+) demo-ready.
 *
 *   APPLY=1 node scripts/cleanup-broken-stock-listings.mjs
 */
import fs from 'node:fs';
import { PrismaClient } from '@prisma/client';
import { resolveUploadAbsPath } from '../dist/utils/imageStore.js';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

const stock = await prisma.product.findMany({
  where: { isAvailable: true, fulfillmentMode: 'STOCK' },
  select: { id: true, nameEn: true, image: true, sellerId: true },
});

const missing = [];
const ok = [];
for (const p of stock) {
  const img = String(p.image || '').trim();
  if (!img.startsWith('/uploads')) {
    missing.push(p);
    continue;
  }
  const abs = resolveUploadAbsPath(img);
  if (!abs || !fs.existsSync(abs)) missing.push(p);
  else ok.push(p);
}

console.log(
  JSON.stringify(
    {
      stockActive: stock.length,
      diskOk: ok.length,
      diskMissing: missing.length,
      apply: APPLY,
      sampleMissing: missing.slice(0, 5).map((p) => ({
        id: p.id,
        nameEn: p.nameEn,
        image: p.image,
      })),
    },
    null,
    2,
  ),
);

if (APPLY && missing.length) {
  const ids = missing.map((p) => p.id);
  const res = await prisma.product.updateMany({
    where: { id: { in: ids } },
    data: { isAvailable: false },
  });
  console.log(`deactivated ${res.count} broken STOCK listings`);
  try {
    const { invalidateSearchIndex } = await import('../dist/services/searchIndex.js');
    invalidateSearchIndex('cleanup-broken-stock');
  } catch (err) {
    console.warn('[cleanup] search index invalidate skipped', err?.message || err);
  }
}

await prisma.$disconnect();
process.exit(missing.length && !APPLY ? 1 : 0);
