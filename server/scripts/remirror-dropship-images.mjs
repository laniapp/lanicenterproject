#!/usr/bin/env node
/**
 * Re-download dropship product images from Amazon ASIN (sourceUrl / sourceExternalId),
 * watermark, and rewrite local /uploads paths.
 *
 * Default: only rows whose current image file is missing on disk.
 * FORCE=1: remirror every Amazon dropship row that has an ASIN (fixes title/image mismatches).
 *
 *   LIMIT=200 APPLY=1 node scripts/remirror-dropship-images.mjs
 *   LIMIT=5000 FORCE=1 APPLY=1 node scripts/remirror-dropship-images.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const FORCE = process.env.FORCE === '1';
const LIMIT = Math.min(parseInt(process.env.LIMIT || '500', 10) || 500, 5000);
const prisma = new PrismaClient();
const UA =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

async function loadImageStore() {
  const mod = await import('../dist/utils/imageStore.js');
  return mod;
}

function asinFrom(url) {
  const m = String(url || '').match(/\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i);
  return m ? m[1].toUpperCase() : null;
}

function asinOf(p) {
  return (
    asinFrom(p.sourceUrl) ||
    String(p.sourceExternalId || '')
      .match(/^([A-Z0-9]{10})/i)?.[1]
      ?.toUpperCase() ||
    null
  );
}

function amazonImage(asin) {
  return `https://m.media-amazon.com/images/P/${asin}.01.LZZZZZZZ.jpg`;
}

async function fetchOgImageJpeg(asin) {
  try {
    const page = await fetch(`https://www.amazon.com/dp/${asin}`, {
      redirect: 'follow',
      headers: {
        'User-Agent': UA,
        'Accept-Language': 'en-US,en;q=0.9',
        Accept: 'text/html,application/xhtml+xml',
      },
    });
    if (!page.ok) return null;
    const html = await page.text();
    const m =
      html.match(/property="og:image"\s+content="([^"]+)"/i) ||
      html.match(/content="([^"]+)"\s+property="og:image"/i);
    const og = (m?.[1] || '').trim();
    if (!og.startsWith('http')) return null;
    return fetchJpeg(og);
  } catch {
    return null;
  }
}

async function fetchAsinJpeg(asin) {
  const primary = await fetchJpeg(amazonImage(asin));
  if (primary) return primary;
  // Many real ASINs return a 43-byte GIF stub on P/{ASIN}; fall back to PDP og:image.
  return fetchOgImageJpeg(asin);
}

const { saveOptimizedUpload, resolveUploadAbsPath } = await loadImageStore();
const fs = await import('node:fs');

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    fulfillmentMode: 'DROPSHIP',
    sourceStore: 'AMAZON',
  },
  select: {
    id: true,
    image: true,
    images: true,
    sellerId: true,
    sourceUrl: true,
    sourceExternalId: true,
  },
});

const todo = products
  .filter((p) => {
    if (!asinOf(p)) return false;
    if (FORCE) return true;
    if (!p.image?.startsWith('/uploads')) return true;
    const abs = resolveUploadAbsPath(p.image);
    return !abs || !fs.existsSync(abs);
  })
  .slice(0, LIMIT);

console.log(
  `[remirror] candidates=${todo.length}/${products.length} dryRun=${!APPLY} force=${FORCE} limit=${LIMIT}`,
);

let ok = 0;
let fail = 0;
const urlCache = new Map();
const asinToLocal = new Map();

async function fetchJpeg(url) {
  if (urlCache.has(url)) return urlCache.get(url);
  try {
    const res = await fetch(url, {
      redirect: 'follow',
      headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
    });
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 500 || buf[0] !== 0xff || buf[1] !== 0xd8) {
      urlCache.set(url, null);
      return null;
    }
    urlCache.set(url, buf);
    return buf;
  } catch {
    urlCache.set(url, null);
    return null;
  }
}

for (const p of todo) {
  const asin = asinOf(p);
  if (!asin) {
    fail++;
    continue;
  }
  if (asinToLocal.has(asin)) {
    const publicUrl = asinToLocal.get(asin);
    if (APPLY && publicUrl && p.image !== publicUrl) {
      await prisma.product.update({
        where: { id: p.id },
        data: { image: publicUrl, images: [publicUrl] },
      });
    }
    ok++;
    continue;
  }
  const buf = await fetchAsinJpeg(asin);
  if (!buf) {
    fail++;
    continue;
  }
  if (!APPLY) {
    asinToLocal.set(asin, `(dry ${buf.length}B)`);
    ok++;
    continue;
  }
  const stem = `amz-${asin.toLowerCase()}-${Date.now().toString(36).slice(-4)}`;
  const saved = await saveOptimizedUpload(buf, 'products', stem, p.sellerId, {
    watermark: true,
  });
  asinToLocal.set(asin, saved.publicUrl);
  await prisma.product.update({
    where: { id: p.id },
    data: { image: saved.publicUrl, images: [saved.publicUrl] },
  });
  ok++;
  if (ok % 25 === 0) process.stdout.write('.');
}

console.log('');
console.log(
  JSON.stringify({
    ok,
    fail,
    uniqueAsins: asinToLocal.size,
    apply: APPLY,
    force: FORCE,
  }),
);
await prisma.$disconnect();
