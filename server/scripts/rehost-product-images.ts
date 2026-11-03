/**
 * Rehost external product images (e.g. dead Unsplash) onto /uploads.
 * Usage: npx tsx scripts/rehost-product-images.ts [--dry]
 */
import { createHash } from 'crypto';
import { prisma } from '../src/db.js';
import { saveOptimizedUpload } from '../src/utils/imageStore.js';
import { invalidateSearchIndex } from '../src/services/searchIndex.js';

const dry = process.argv.includes('--dry');

/** Stock sites are not a product photo. Never copy them into /uploads. */
function isStockHost(url: string): boolean {
  try {
    return /(?:^|\.)(?:unsplash\.com|pexels\.com|pixabay\.com|shutterstock\.com)$/i.test(new URL(url).hostname);
  } catch {
    return false;
  }
}

async function fetchImage(url: string): Promise<Buffer | null> {
  try {
    const res = await fetch(url, {
      redirect: 'follow',
      signal: AbortSignal.timeout(20_000),
      headers: { 'User-Agent': 'LaniCenterImageRehost/1.0' }
    });
    if (!res.ok) return null;
    const ct = String(res.headers.get('content-type') || '');
    if (ct && !ct.includes('image') && !ct.includes('octet-stream')) return null;
    const buf = Buffer.from(await res.arrayBuffer());
    return buf.length > 500 ? buf : null;
  } catch {
    return null;
  }
}

async function main() {
  const products = await (prisma as any).product.findMany({
    select: {
      id: true,
      sku: true,
      sellerId: true,
      image: true,
      category: true,
      nameEn: true,
      nameCkb: true
    }
  });

  const external = products.filter((p: any) =>
    /^https?:\/\//i.test(String(p.image || '')) && !String(p.image).includes('/uploads/')
  );
  console.log(`External images: ${external.length}/${products.length}`);

  // Group by exact image URL
  const byUrl = new Map<string, any[]>();
  for (const p of external) {
    const u = String(p.image);
    if (!byUrl.has(u)) byUrl.set(u, []);
    byUrl.get(u)!.push(p);
  }

  let ok = 0;
  let fail = 0;
  const urlToLocal = new Map<string, string>();

  for (const [url, group] of byUrl) {
    const sample = group[0];
    const sellerId = sample.sellerId;
    const hash = createHash('sha1').update(url).digest('hex').slice(0, 10);
    const stem = `rehost-${hash}`;

    if (isStockHost(url)) {
      console.warn('skip stock photo', url.slice(0, 80));
      fail += 1;
      continue;
    }
    const buf = await fetchImage(url);
    if (!buf) {
      console.error('FAIL', url.slice(0, 80));
      fail += 1;
      continue;
    }

    if (dry) {
      console.log('dry ok', group.length, url.slice(0, 70));
      ok += group.length;
      continue;
    }

    const saved = await saveOptimizedUpload(buf, 'products', stem, sellerId);
    urlToLocal.set(url, saved.publicUrl);
    await (prisma as any).product.updateMany({
      where: { id: { in: group.map((g: any) => g.id) } },
      data: { image: saved.publicUrl }
    });
    console.log(`… ${group.length} → ${saved.publicUrl}`);
    ok += group.length;
  }

  if (!dry) invalidateSearchIndex('rehost-images');
  console.log({ ok, fail, unique: byUrl.size, dry });
  await prisma.$disconnect();
  process.exit(fail && !ok ? 1 : 0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
