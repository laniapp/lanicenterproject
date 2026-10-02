#!/usr/bin/env node
/**
 * Assign dropship products to mirrored amz-* watermarked uploads by title bucket.
 * Uses consensus images already popular within each tight bucket, then round-robin.
 *
 *   APPLY=1 node scripts/remap-dropship-amz-pool.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    fulfillmentMode: 'DROPSHIP',
    OR: [
      { image: { contains: '/products/amz-' } },
      { image: { contains: 'media-amazon.com' } },
      { sourceStore: 'AMAZON' },
    ],
  },
  select: { id: true, nameEn: true, image: true },
});

const poolRows = await prisma.product.findMany({
  where: { image: { contains: '/products/amz-' } },
  select: { image: true },
  distinct: ['image'],
});
const pool = [...new Set(poolRows.map((r) => r.image).filter(Boolean))];
if (!pool.length) {
  console.error('[remap] no amz-* mirrored images found');
  process.exit(1);
}

function bucket(name) {
  const t = String(name || '').toLowerCase();
  // Tight buckets first — avoid AirPods ↔ Galaxy Buds cross-assign
  if (/airpods/.test(t)) return 'airpods';
  if (/galaxy buds|buds fe|buds 2|buds live|buds pro/.test(t)) return 'galaxy_buds';
  if (/earbuds|buds|wf-1000/.test(t)) return 'earbuds';
  if (/headphone|wh-1000|sony|bose/.test(t)) return 'headphones';
  if (/airtag/.test(t)) return 'airtag';
  if (/kindle|scribe|paperwhite/.test(t)) return 'kindle';
  if (/fire tv|fire stick/.test(t)) return 'fire_tv';
  if (/fire hd|tablet/.test(t)) return 'tablet';
  if (/echo|alexa|speaker|dot /.test(t)) return 'speaker';
  if (/mouse|logitech/.test(t)) return 'mouse';
  if (/anker|powercore|charger|power bank|powerbank/.test(t)) return 'charger';
  if (/iphone|galaxy s|pixel \d/.test(t)) return 'phone';
  if (/fryer|instant pot|ninja|cook/.test(t)) return 'kitchen';
  return 'other';
}

const groups = new Map();
for (const p of products) {
  const b = bucket(p.nameEn);
  if (!groups.has(b)) groups.set(b, []);
  groups.get(b).push(p);
}

function consensusPool(rows) {
  const counts = new Map();
  for (const p of rows) {
    if (!p.image || !String(p.image).includes('/products/amz-')) continue;
    counts.set(p.image, (counts.get(p.image) || 0) + 1);
  }
  const ranked = [...counts.entries()].sort((a, b) => b[1] - a[1]).map(([u]) => u);
  if (ranked.length >= 2) return ranked;
  return pool;
}

let updated = 0;
const summary = {};
for (const [b, rows] of groups) {
  const localPool = consensusPool(rows);
  let offset = [...b].reduce((h, c) => h + c.charCodeAt(0), 0) % localPool.length;
  summary[b] = { n: rows.length, pool: localPool.length, images: new Set() };
  for (let i = 0; i < rows.length; i++) {
    const want = localPool[(offset + i) % localPool.length];
    summary[b].images.add(want);
    const p = rows[i];
    if (p.image === want) continue;
    if (APPLY) {
      await prisma.product.update({
        where: { id: p.id },
        data: { image: want, images: [want] },
      });
    }
    updated++;
  }
  summary[b].images = summary[b].images.size;
}

console.log(
  JSON.stringify(
    { products: products.length, pool: pool.length, updated, summary, apply: APPLY },
    null,
    2,
  ),
);
if (!APPLY) console.log('[remap] re-run with APPLY=1');
await prisma.$disconnect();
