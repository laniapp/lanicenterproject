#!/usr/bin/env node
/**
 * Download unique Amazon CDN product images, watermark via Lani imageStore,
 * and rewrite product.image / images to local /uploads paths.
 *
 *   APPLY=1 node scripts/mirror-amazon-images.mjs
 */
import { PrismaClient } from '@prisma/client';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();
const UA =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

async function loadSave() {
  try {
    const mod = await import('../dist/utils/imageStore.js');
    return mod.saveOptimizedUpload;
  } catch {
    try {
      // tsx / ts-node path when dist missing
      const mod = await import('../src/utils/imageStore.ts');
      return mod.saveOptimizedUpload;
    } catch (e) {
      console.error('[mirror] cannot load imageStore:', e.message || e);
      process.exit(1);
    }
  }
}

const saveOptimizedUpload = await loadSave();

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    image: { contains: 'media-amazon.com' },
  },
  select: { id: true, image: true, images: true, sellerId: true },
});

const byUrl = new Map();
for (const p of products) {
  const url = String(p.image || '').trim();
  if (!url) continue;
  if (!byUrl.has(url)) byUrl.set(url, []);
  byUrl.get(url).push(p);
}

console.log(
  `[mirror] products=${products.length} uniqueUrls=${byUrl.size} dryRun=${!APPLY}`,
);

const urlToLocal = new Map();
let ok = 0;
let fail = 0;

for (const [url, rows] of byUrl) {
  try {
    const res = await fetch(url, {
      headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
    });
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 500 || buf[0] !== 0xff || buf[1] !== 0xd8) {
      console.warn('[mirror] skip non-jpeg', url, buf.length);
      fail++;
      continue;
    }
    if (!APPLY) {
      urlToLocal.set(url, `(would watermark ${buf.length}B)`);
      ok++;
      continue;
    }
    const sellerId = rows[0].sellerId || 'platform';
    const stem = `amz-${Date.now().toString(36)}-${ok}`;
    const saved = await saveOptimizedUpload(buf, 'products', stem, sellerId, {
      watermark: true,
    });
    urlToLocal.set(url, saved.publicUrl);
    ok++;
    process.stdout.write('.');
  } catch (e) {
    fail++;
    console.warn('\n[mirror] fail', url, e.message || e);
  }
}
console.log('');

let updated = 0;
if (APPLY) {
  for (const [url, local] of urlToLocal) {
    if (!local.startsWith('/uploads')) continue;
    const ids = byUrl.get(url).map((r) => r.id);
    await prisma.product.updateMany({
      where: { id: { in: ids } },
      data: { image: local, images: [local] },
    });
    updated += ids.length;
  }
}

console.log(
  JSON.stringify(
    {
      uniqueOk: ok,
      uniqueFail: fail,
      productsUpdated: updated,
      sample: [...urlToLocal.entries()].slice(0, 5),
      apply: APPLY,
    },
    null,
    2,
  ),
);
if (!APPLY) console.log('[mirror] re-run with APPLY=1 to write');
await prisma.$disconnect();
