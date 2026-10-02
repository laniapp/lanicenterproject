#!/usr/bin/env node
/**
 * Restore dropship images to all on-disk amz-* watermarked files (round-robin by title bucket).
 *
 *   APPLY=1 node scripts/restore-amz-pool-from-disk.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function walk(dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const name of fs.readdirSync(dir)) {
    const p = path.join(dir, name);
    const st = fs.statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (/amz-.*\.(webp|jpe?g|png)$/i.test(name)) out.push(p);
  }
  return out;
}

const dataRoot = process.env.LANI_DATA_ROOT?.trim();
const uploadsCandidates = [
  dataRoot ? path.join(dataRoot, 'uploads') : null,
  path.join(root, 'public', 'uploads'),
  path.join(root, 'uploads'),
].filter(Boolean);

const files = [];
for (const dir of uploadsCandidates) {
  walk(dir, files);
  if (files.length) break;
}
const pool = files.map((abs) => {
  const norm = abs.replace(/\\/g, '/');
  const marker = norm.indexOf('/uploads/');
  if (marker >= 0) return norm.slice(marker);
  const orgMarker = norm.indexOf('/organizations/');
  if (orgMarker >= 0) return `/uploads${norm.slice(orgMarker)}`;
  const rel = path.relative(path.join(root, 'public'), abs).split(path.sep).join('/');
  return rel.startsWith('/') ? rel : `/${rel}`;
});

console.log(`[restore] found ${pool.length} amz files on disk`);
if (!pool.length) process.exit(1);

const products = await prisma.product.findMany({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
  select: { id: true, nameEn: true, image: true, sellerId: true },
});

function diskExists(publicPath) {
  if (!publicPath?.startsWith('/uploads')) return true;
  for (const base of uploadsCandidates) {
    const abs = path.join(base, publicPath.replace(/^\/uploads\/?/, ''));
    if (fs.existsSync(abs)) return true;
  }
  const rel = publicPath.replace(/^\//, '');
  if (fs.existsSync(path.join(root, 'public', rel))) return true;
  return false;
}
function bucket(name) {
  const t = String(name || '').toLowerCase();
  if (/airpods|earbuds|buds|wf-1000|airtag|headphone|wh-1000|sony/.test(t))
    return 0;
  if (/kindle|scribe|paperwhite/.test(t)) return 1;
  if (/fire hd|tablet|fire tv/.test(t)) return 2;
  if (/echo|alexa|speaker|dot /.test(t)) return 3;
  if (/mouse|logitech/.test(t)) return 4;
  if (/charger|anker|powercore/.test(t)) return 5;
  if (/fryer|instant pot|ninja|cook/.test(t)) return 6;
  return 7;
}

let updated = 0;
let alreadyOk = 0;
const used = new Set();
for (let i = 0; i < products.length; i++) {
  const p = products[i];
  const b = bucket(p.nameEn);
  const want = pool[(b * 3 + i) % pool.length];
  used.add(want);
  if (p.image === want && diskExists(want)) {
    alreadyOk++;
    continue;
  }
  if (!diskExists(p.image) || p.image !== want) {
    if (APPLY) {
      await prisma.product.update({
        where: { id: p.id },
        data: { image: want, images: [want] },
      });
    }
    updated++;
  }
}

console.log(
  JSON.stringify(
    {
      products: products.length,
      pool: pool.length,
      uniqueAssigned: used.size,
      alreadyOk,
      updated,
      apply: APPLY,
      samplePool: pool.slice(0, 8),
    },
    null,
    2,
  ),
);
await prisma.$disconnect();
