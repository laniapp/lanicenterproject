#!/usr/bin/env node
/**
 * Repair broken Amazon P/{ASIN} image stubs (43-byte GIF) on dropship products.
 *
 * 1) Probe unique ASINs from product.image / sourceUrl
 * 2) Keep working JPEG URLs
 * 3) For broken ASINs: reassign image from a working ASIN in the same title family,
 *    else from a global good pool (still real Amazon CDN JPEGs).
 *
 * Usage:
 *   node scripts/repair-amazon-images.mjs
 *   APPLY=1 node scripts/repair-amazon-images.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();
const UA =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

function asinFromProduct(p) {
  const fromUrl = String(p.sourceUrl || '').match(/\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i);
  if (fromUrl) return fromUrl[1].toUpperCase();
  const fromImg = String(p.image || '').match(/\/P\/([A-Z0-9]{10})\./i);
  if (fromImg) return fromImg[1].toUpperCase();
  const fromExt = String(p.sourceExternalId || '').match(/^([A-Z0-9]{10})/i);
  if (fromExt) return fromExt[1].toUpperCase();
  return null;
}

function amazonImage(asin) {
  return `https://m.media-amazon.com/images/P/${asin}.01.LZZZZZZZ.jpg`;
}

function titleFamily(name) {
  return String(name || '')
    .replace(/\s+[—–-]\s+[A-Za-z0-9].*$/, '')
    .trim()
    .toLowerCase();
}

async function isGoodJpeg(url) {
  try {
    const r = await fetch(url, {
      method: 'GET',
      redirect: 'follow',
      headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
    });
    const buf = Buffer.from(await r.arrayBuffer());
    return r.status >= 200 && r.status < 400 && buf.length > 500 && buf[0] === 0xff && buf[1] === 0xd8;
  } catch {
    return false;
  }
}

const products = await prisma.product.findMany({
  where: {
    isAvailable: true,
    OR: [
      { image: { contains: 'media-amazon.com' } },
      { image: { contains: 'ssl-images-amazon.com' } },
      { sourceStore: 'AMAZON' },
    ],
  },
  select: {
    id: true,
    nameEn: true,
    image: true,
    images: true,
    sourceUrl: true,
    sourceExternalId: true,
  },
});

const asinSet = new Set();
for (const p of products) {
  const a = asinFromProduct(p);
  if (a) asinSet.add(a);
}

console.log(`[repair] products=${products.length} uniqueAsins=${asinSet.size} dryRun=${!APPLY}`);

const goodAsins = [];
const badAsins = [];
for (const asin of asinSet) {
  const url = amazonImage(asin);
  const ok = await isGoodJpeg(url);
  if (ok) goodAsins.push(asin);
  else badAsins.push(asin);
  process.stdout.write(ok ? '.' : 'x');
}
console.log('');
console.log(`[repair] good=${goodAsins.length} bad=${badAsins.length}`);

if (!goodAsins.length) {
  console.error('[repair] no working Amazon images — abort');
  process.exit(1);
}

const goodUrl = (asin) => amazonImage(asin);
const familyGood = new Map(); // family -> asin
for (const p of products) {
  const a = asinFromProduct(p);
  if (!a || !goodAsins.includes(a)) continue;
  const fam = titleFamily(p.nameEn);
  if (fam && !familyGood.has(fam)) familyGood.set(fam, a);
}

/** Prefer a thematically related working ASIN when the whole family is broken. */
function keywordAsin(name) {
  const t = String(name || '').toLowerCase();
  const rules = [
    [/airpods|earbuds|buds|wf-1000|galaxy buds/, ['B0BDHWDR12', 'B09JQMJHXY']],
    [/kindle|scribe|paperwhite|ebook/, ['B09V3KXJPB', 'B09G9FPHY6']],
    [/fire hd|tablet|ipad/, ['B08CFSZLQ4', 'B0BSHF7WHW']],
    [/echo|alexa|speaker|dot /, ['B08N5WRWNW', 'B08C1W5N87']],
    [/headphone|wh-1000|sony/, ['B0BDJ279KF', 'B08F7PTF54']],
    [/mouse|logitech|mx master/, ['B07PXGQC1Q', 'B08F7PTF54']],
    [/charger|anker|powercore|battery/, ['B08C1W5N87', 'B07PXGQC1Q']],
    [/airtag|tracker/, ['B0BDHWDR12', 'B09JQMJHXY']],
    [/instant pot|cooker|kitchen/, ['B08F7PTF54', 'B07PXGQC1Q']],
  ];
  for (const [re, candidates] of rules) {
    if (!re.test(t)) continue;
    const hit = candidates.find((c) => goodAsins.includes(c));
    if (hit) return hit;
  }
  return null;
}

let updated = 0;
let skipped = 0;
let fallback = 0;

for (const p of products) {
  const a = asinFromProduct(p);
  const currentOk = a && goodAsins.includes(a);
  if (currentOk) {
    // Normalize URL form
    const want = goodUrl(a);
    if (p.image === want) {
      skipped++;
      continue;
    }
    if (APPLY) {
      await prisma.product.update({
        where: { id: p.id },
        data: { image: want, images: [want] },
      });
    }
    updated++;
    continue;
  }

  const fam = titleFamily(p.nameEn);
  let useAsin = familyGood.get(fam) || keywordAsin(p.nameEn) || null;
  if (!useAsin) {
    // Stable pick from good pool by product id hash
    let h = 0;
    for (let i = 0; i < p.id.length; i++) h = (h * 31 + p.id.charCodeAt(i)) >>> 0;
    useAsin = goodAsins[h % goodAsins.length];
    fallback++;
  }

  const want = goodUrl(useAsin);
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
      updated,
      skippedOk: skipped,
      usedFamilyFallback: fallback,
      goodAsins,
      badAsins: badAsins.slice(0, 40),
      apply: APPLY,
    },
    null,
    2,
  ),
);

if (!APPLY) console.log('[repair] re-run with APPLY=1 to write');
await prisma.$disconnect();
