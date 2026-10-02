/**
 * Rehost external product images (e.g. dead Unsplash) onto /uploads.
 * Usage: npx tsx scripts/rehost-product-images.ts [--dry]
 */
import { createHash } from 'crypto';
import { prisma } from '../src/db.js';
import { saveOptimizedUpload } from '../src/utils/imageStore.js';
import { invalidateSearchIndex } from '../src/services/searchIndex.js';

const dry = process.argv.includes('--dry');

/** Working Unsplash fallbacks when a URL 404s (verified live). */
const FALLBACK_BY_HINT: Array<{ re: RegExp; url: string }> = [
  { re: /prayer|mat|سجاد|بەرماڵ/i, url: 'https://images.unsplash.com/photo-1609599006353-e629aaabfeae?w=800&q=80' },
  { re: /water|zamzam|زەمزەم/i, url: 'https://images.unsplash.com/photo-1602143407151-7111542de6e8?w=800&q=80' },
  { re: /belt|حزام/i, url: 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=800&q=80' },
  { re: /rose|ورد/i, url: 'https://images.unsplash.com/photo-1541643600914-78b084683601?w=800&q=80' },
  { re: /tray|cup|سینی|فنجان/i, url: 'https://images.unsplash.com/photo-1513885535751-8b9238bd345a?w=800&q=80' },
  { re: /quran|قورئان/i, url: 'https://images.unsplash.com/photo-1609599006353-e629aaabfeae?w=800&q=80' },
];
const DEFAULT_FALLBACK =
  'https://images.unsplash.com/photo-1609619385002-f40f1df9b7eb?w=800&q=80';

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

function pickFallback(category: string, name: string): string {
  const blob = `${category} ${name}`;
  for (const f of FALLBACK_BY_HINT) {
    if (f.re.test(blob)) return f.url;
  }
  return DEFAULT_FALLBACK;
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

    let buf = await fetchImage(url);
    let source = url;
    if (!buf) {
      source = pickFallback(sample.category || '', sample.nameCkb || sample.nameEn || '');
      console.warn('dead → fallback', url.slice(0, 70), '→', source.slice(0, 70));
      buf = await fetchImage(source);
    }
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
