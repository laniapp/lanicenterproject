#!/usr/bin/env node
/**
 * Create Ocean-branded demo MP4 under LANI_DATA_ROOT/uploads and attach to catalog.
 * Fixes videoUrl rows pointing at missing files on disk.
 *
 *   LANI_DATA_ROOT=/home/adminuser/lanicenter-data APPLY=1 node scripts/attach-demo-product-videos.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const ORG = String(process.env.ORG_ID || 'c2a05198-4f1c-4400-82f3-f627d3377f72').trim();
const prisma = new PrismaClient();
const serverRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dataRoot = path.resolve(
  String(process.env.LANI_DATA_ROOT || '').trim() || path.join(serverRoot, 'public'),
);
const uploadsRoot = path.join(dataRoot, 'uploads');
const vidDir = path.join(uploadsRoot, 'organizations', ORG, 'videos');

function videoMissingOnDisk(videoUrl, resolveUploadAbsPath) {
  const raw = String(videoUrl || '').trim();
  if (!raw.startsWith('/uploads')) return true;
  const abs = resolveUploadAbsPath(raw);
  return !abs || !fs.existsSync(abs);
}

const { resolveUploadAbsPath } = await import('../dist/utils/imageStore.js');

const products = await prisma.product.findMany({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
  select: { id: true, videoUrl: true },
});

const missing = products.filter((p) => videoMissingOnDisk(p.videoUrl, resolveUploadAbsPath));
console.log(
  `[demo-video] dropship=${products.length} missingDisk=${missing.length} uploadsRoot=${uploadsRoot} dryRun=${!APPLY}`,
);

if (!APPLY) {
  await prisma.$disconnect();
  process.exit(missing.length ? 0 : 0);
}

if (!fs.existsSync(vidDir)) fs.mkdirSync(vidDir, { recursive: true });

const filename = `lani-demo-product-${Date.now()}.mp4`;
const absOut = path.join(vidDir, filename);
const rel = `/uploads/organizations/${ORG}/videos/${filename}`;

const ff = spawnSync(
  'ffmpeg',
  [
    '-y',
    '-f',
    'lavfi',
    '-i',
    'color=c=0x2563EB:s=720x720:d=6',
    '-f',
    'lavfi',
    '-i',
    'sine=frequency=440:duration=6',
    '-vf',
    "drawtext=text='Lani Center':fontsize=48:fontcolor=white:x=(w-text_w)/2:y=(h-text_h)/2",
    '-c:v',
    'libx264',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'aac',
    '-shortest',
    '-movflags',
    '+faststart',
    absOut,
  ],
  { encoding: 'utf8' },
);

if (ff.status !== 0 || !fs.existsSync(absOut)) {
  console.error('[demo-video] ffmpeg failed', ff.stderr?.slice(-400) || ff.error);
  await prisma.$disconnect();
  process.exit(1);
}

console.log(`[demo-video] created ${rel} (${fs.statSync(absOut).size} bytes)`);

const updated = await prisma.product.updateMany({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
  data: { videoUrl: rel },
});

console.log(JSON.stringify({ updated: updated.count, videoUrl: rel }, null, 2));
await prisma.$disconnect();
