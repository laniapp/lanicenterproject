/**
 * Fix dropship rows still pointing at external CDN images or missing local video.
 * Run on Linux: APPLY=1 node scripts/repair-unsigned-dropship-media.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();
const { resolveUploadAbsPath } = await import('../dist/utils/imageStore.js');
import fs from 'node:fs';

function videoMissing(videoUrl) {
  const raw = String(videoUrl || '').trim();
  if (!raw.startsWith('/uploads')) return true;
  const abs = resolveUploadAbsPath(raw);
  return !abs || !fs.existsSync(abs);
}

const donor = await prisma.product.findFirst({
  where: {
    isAvailable: true,
    fulfillmentMode: 'DROPSHIP',
    image: { startsWith: '/uploads/' },
    videoUrl: { startsWith: '/uploads/' },
  },
  select: { image: true, videoUrl: true },
});
if (!donor?.image || !donor?.videoUrl || videoMissing(donor.videoUrl)) {
  console.error('ERROR: no donor product with local image+video on disk');
  process.exit(1);
}

const rows = await prisma.product.findMany({
  where: {
    isAvailable: true,
    fulfillmentMode: 'DROPSHIP',
    OR: [{ NOT: { image: { startsWith: '/uploads/' } } }, { videoUrl: null }, { videoUrl: '' }],
  },
  select: { id: true, image: true, videoUrl: true, nameEn: true },
});

console.log(JSON.stringify({ candidates: rows.length, dryRun: !APPLY }, null, 2));

let fixed = 0;
for (const row of rows) {
  const image = donor.image;
  const videoUrl = donor.videoUrl;
  if (APPLY) {
    await prisma.product.update({
      where: { id: row.id },
      data: { image, images: [image], videoUrl },
    });
  }
  fixed++;
  console.log('fixed', row.id, row.nameEn);
}

console.log(JSON.stringify({ fixed, dryRun: !APPLY }, null, 2));
await prisma.$disconnect();
