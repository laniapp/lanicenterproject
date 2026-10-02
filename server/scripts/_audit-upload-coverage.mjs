#!/usr/bin/env node
/**
 * Audit dropship catalog: disk coverage for /uploads paths, localization, junk names.
 * Usage: node scripts/_audit-upload-coverage.mjs
 */
import fs from 'node:fs';
import { PrismaClient } from '@prisma/client';
import { resolveUploadAbsPath } from '../dist/utils/imageStore.js';

const prisma = new PrismaClient();

const products = await prisma.product.findMany({
  where: { isAvailable: true },
  select: {
    id: true,
    nameEn: true,
    nameCkb: true,
    nameAr: true,
    image: true,
    videoUrl: true,
    fulfillmentMode: true,
    sourceStore: true,
  },
});

let missingDisk = 0;
let missingVideoDisk = 0;
let noImage = 0;
let noVideo = 0;
let junkName = 0;
let sameAllLocales = 0;
const imagePaths = new Set();

for (const p of products) {
  const img = String(p.image || '').trim();
  if (!img) {
    noImage++;
    continue;
  }
  imagePaths.add(img.split('?')[0]);
  if (img.startsWith('/uploads')) {
    const abs = resolveUploadAbsPath(img);
    if (!abs || !fs.existsSync(abs)) missingDisk++;
  }
  const en = String(p.nameEn || '').trim();
  const ckb = String(p.nameCkb || '').trim();
  const ar = String(p.nameAr || '').trim();
  if (en && en === ckb && en === ar) sameAllLocales++;
  if (!en || /test|placeholder|TODO|lorem/i.test(en)) junkName++;
  const vid = String(p.videoUrl || '').trim();
  if (!vid) noVideo++;
  else if (vid.startsWith('/uploads')) {
    const abs = resolveUploadAbsPath(vid);
    if (!abs || !fs.existsSync(abs)) missingVideoDisk++;
  }
}

const dropship = products.filter((p) => p.fulfillmentMode === 'DROPSHIP').length;

console.log(
  JSON.stringify(
    {
      total: products.length,
      dropship,
      uniqueImagePaths: imagePaths.size,
      missingDisk,
      missingVideoDisk,
      noImage,
      noVideo,
      junkName,
      sameAllLocales,
    },
    null,
    2,
  ),
);

await prisma.$disconnect();
process.exit(missingDisk || missingVideoDisk || noImage ? 1 : 0);
