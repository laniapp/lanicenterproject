#!/usr/bin/env node
/**
 * Fix dropship title↔image mismatches when seed ASINs don't match product names.
 * Groups products by Amazon ASIN (sourceExternalId / sourceUrl / amz-* path),
 * learns each ASIN's majority title bucket, then reassigns products whose title
 * bucket disagrees to a consensus image from a matching-ASIN pool.
 *
 *   APPLY=1 node scripts/fix-dropship-title-images.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

function bucket(name) {
  const t = String(name || '').toLowerCase();
  if (/airpods/.test(t)) return 'airpods';
  if (/galaxy buds|buds fe|buds 2|buds live|buds pro/.test(t)) return 'galaxy_buds';
  if (/beats studio buds|jabra|wf-1000|earbuds|buds/.test(t)) return 'earbuds';
  if (/headphone|wh-1000|sony|bose/.test(t)) return 'headphones';
  if (/airtag/.test(t)) return 'airtag';
  if (/kindle|scribe|paperwhite/.test(t)) return 'kindle';
  if (/fire tv|fire stick/.test(t)) return 'fire_tv';
  if (/fire hd|tablet|ipad/.test(t)) return 'tablet';
  if (/echo|alexa|speaker|dot /.test(t)) return 'speaker';
  if (/mouse|logitech/.test(t)) return 'mouse';
  if (/anker|powercore|charger|power bank|powerbank/.test(t)) return 'charger';
  if (/iphone|galaxy s|pixel \d/.test(t)) return 'phone';
  if (/fryer|instant pot|ninja|cook/.test(t)) return 'kitchen';
  return 'other';
}

function asinOf(p) {
  const fromUrl = String(p.sourceUrl || '').match(
    /\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i,
  );
  if (fromUrl) return fromUrl[1].toUpperCase();
  const fromExt = String(p.sourceExternalId || '').match(/^([A-Z0-9]{10})/i);
  if (fromExt) return fromExt[1].toUpperCase();
  const fromPath = String(p.image || '').match(/amz-([a-z0-9]{10})-/i);
  return fromPath ? fromPath[1].toUpperCase() : null;
}

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    fulfillmentMode: 'DROPSHIP',
    sourceStore: 'AMAZON',
  },
  select: {
    id: true,
    nameEn: true,
    image: true,
    sourceUrl: true,
    sourceExternalId: true,
  },
});

/** @type {Map<string, {asin:string, bucket:string, image:string}[]>} */
const byAsin = new Map();
for (const p of products) {
  const asin = asinOf(p);
  if (!asin || !p.image) continue;
  const b = bucket(p.nameEn);
  if (!byAsin.has(asin)) byAsin.set(asin, []);
  byAsin.get(asin).push({ asin, bucket: b, image: p.image, id: p.id, nameEn: p.nameEn });
}

/** asin → majority bucket */
const asinBucket = new Map();
/** bucket → list of images from ASINs whose majority is that bucket */
const bucketImages = new Map();

for (const [asin, rows] of byAsin) {
  const counts = new Map();
  for (const r of rows) counts.set(r.bucket, (counts.get(r.bucket) || 0) + 1);
  let best = 'other';
  let n = -1;
  for (const [b, c] of counts) {
    if (c > n) {
      n = c;
      best = b;
    }
  }
  asinBucket.set(asin, best);
  if (!bucketImages.has(best)) bucketImages.set(best, []);
  const imgs = [...new Set(rows.map((r) => r.image))];
  bucketImages.get(best).push(...imgs);
}

for (const [b, imgs] of bucketImages) {
  bucketImages.set(b, [...new Set(imgs)]);
}

let mismatched = 0;
let updated = 0;
const perBucket = {};
const cursor = new Map();

for (const p of products) {
  const asin = asinOf(p);
  const want = bucket(p.nameEn);
  const have = asin ? asinBucket.get(asin) : null;
  if (!asin || !have || have === want) continue;
  mismatched++;
  const pool = bucketImages.get(want) || [];
  if (!pool.length) continue;
  const i = cursor.get(want) || 0;
  const next = pool[i % pool.length];
  cursor.set(want, i + 1);
  perBucket[want] = (perBucket[want] || 0) + 1;
  if (p.image === next) continue;
  if (APPLY) {
    await prisma.product.update({
      where: { id: p.id },
      data: { image: next, images: [next] },
    });
  }
  updated++;
}

console.log(
  JSON.stringify(
    {
      products: products.length,
      asins: byAsin.size,
      mismatched,
      updated,
      perBucket,
      apply: APPLY,
    },
    null,
    2,
  ),
);
if (!APPLY) console.log('[fix] re-run with APPLY=1');
await prisma.$disconnect();
