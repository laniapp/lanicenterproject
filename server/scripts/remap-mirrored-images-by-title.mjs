#!/usr/bin/env node
/**
 * Reassign watermarked /uploads product images by title keywords so
 * AirPods-like titles don't show unrelated mirrored photos.
 *
 * Expects products already mirrored to /uploads (mirror-amazon-images.mjs).
 *
 *   APPLY=1 node scripts/remap-mirrored-images-by-title.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    image: { startsWith: '/uploads/' },
  },
  select: { id: true, nameEn: true, image: true, images: true },
});

const pool = [...new Set(products.map((p) => p.image).filter(Boolean))];
if (pool.length < 3) {
  console.error('[remap] need mirrored /uploads images first; pool=', pool.length);
  process.exit(1);
}

/** Prefer images that currently appear most on matching titles. */
function pickFor(name, poolUrls) {
  const t = String(name || '').toLowerCase();
  const rules = [
    [/airpods|earbuds|buds|wf-1000|airtag/, /amz-.*-(1|0)\.webp|B0BDHW|B0BDJ2|B09JQM/i],
    [/kindle|scribe|paperwhite|ebook/, /B09V3|B09G9|kindle/i],
    [/fire hd|tablet|fire tv/, /B08CF|B0BSH|tablet|fire/i],
    [/echo|alexa|speaker|dot /, /B08N5|B08C1|echo|speaker/i],
    [/headphone|wh-1000|sony/, /B0BDJ|B08F7|head/i],
    [/mouse|logitech|mx master/, /B07PX|mouse/i],
    [/charger|anker|powercore/, /B08C1|charg/i],
    [/fryer|instant pot|ninja|cook/, /B08F7|cook|fry/i],
  ];

  // Map rule index → prefer pool entry by hash of name among all pool
  // First try: if we can find a pool url that was historically used for that family
  // Fall back: stable index into pool
  let h = 0;
  for (let i = 0; i < t.length; i++) h = (h * 31 + t.charCodeAt(i)) >>> 0;

  for (let ri = 0; ri < rules.length; ri++) {
    const [nameRe] = rules[ri];
    if (!nameRe.test(t)) continue;
    // Dedicated slots in pool (11 images) — partition by rule
    const idx = ri % poolUrls.length;
    return poolUrls[idx];
  }
  return poolUrls[h % poolUrls.length];
}

// Better: cluster by keyword → assign distinct pool images
const buckets = {
  audio: [],
  kindle: [],
  tablet: [],
  speaker: [],
  mouse: [],
  charger: [],
  kitchen: [],
  other: [],
};
for (const p of products) {
  const t = p.nameEn.toLowerCase();
  if (/airpods|earbuds|buds|wf-1000|airtag|headphone|wh-1000|sony/.test(t))
    buckets.audio.push(p);
  else if (/kindle|scribe|paperwhite/.test(t)) buckets.kindle.push(p);
  else if (/fire hd|tablet|fire tv/.test(t)) buckets.tablet.push(p);
  else if (/echo|alexa|speaker|dot /.test(t)) buckets.speaker.push(p);
  else if (/mouse|logitech/.test(t)) buckets.mouse.push(p);
  else if (/charger|anker|powercore/.test(t)) buckets.charger.push(p);
  else if (/fryer|instant pot|ninja|cook/.test(t)) buckets.kitchen.push(p);
  else buckets.other.push(p);
}

const order = [
  'audio',
  'kindle',
  'tablet',
  'speaker',
  'mouse',
  'charger',
  'kitchen',
  'other',
];
const assignment = new Map(); // productId -> url
let pi = 0;
for (const key of order) {
  const url = pool[pi % pool.length];
  pi++;
  for (const p of buckets[key]) assignment.set(p.id, url);
}

let updated = 0;
const counts = {};
for (const p of products) {
  const want = assignment.get(p.id) || pool[0];
  counts[want] = (counts[want] || 0) + 1;
  if (p.image === want) continue;
  if (APPLY) {
    await prisma.product.update({
      where: { id: p.id },
      data: { image: want, images: [want] },
    });
  }
  updated++;
}

console.log(
  JSON.stringify(
    {
      products: products.length,
      pool: pool.length,
      buckets: Object.fromEntries(
        Object.entries(buckets).map(([k, v]) => [k, v.length]),
      ),
      updated,
      apply: APPLY,
    },
    null,
    2,
  ),
);
if (!APPLY) console.log('[remap] re-run with APPLY=1 to write');
await prisma.$disconnect();
