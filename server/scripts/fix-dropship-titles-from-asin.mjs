#!/usr/bin/env node
/**
 * Repair dropship titles so they match the Amazon ASIN on sourceUrl/sourceExternalId.
 * Fetches ~unique ASIN product pages only (not a mass catalog scrape).
 *
 *   APPLY=1 node scripts/fix-dropship-titles-from-asin.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

function asinOf(p) {
  const fromUrl = String(p.sourceUrl || '').match(
    /\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i,
  );
  if (fromUrl) return fromUrl[1].toUpperCase();
  const fromExt = String(p.sourceExternalId || '').match(/^([A-Z0-9]{10})/i);
  return fromExt ? fromExt[1].toUpperCase() : null;
}

function cleanTitle(raw) {
  let t = String(raw || '')
    .replace(/\s+/g, ' ')
    .replace(/\s*:\s*Amazon\.com.*$/i, '')
    .replace(/\s*-\s*Amazon\.com.*$/i, '')
    .replace(/\s*\|\s*Amazon\.com.*$/i, '')
    .trim();
  if (t.length > 140) t = t.slice(0, 137).trim() + '…';
  return t;
}

async function fetchTitle(asin) {
  const url = `https://www.amazon.com/dp/${asin}`;
  try {
    const res = await fetch(url, {
      redirect: 'follow',
      headers: {
        'User-Agent': UA,
        'Accept-Language': 'en-US,en;q=0.9',
        Accept: 'text/html,application/xhtml+xml',
      },
    });
    const html = await res.text();
    const og = html.match(
      /property=["']og:title["']\s+content=["']([^"']+)["']/i,
    ) || html.match(
      /content=["']([^"']+)["']\s+property=["']og:title["']/i,
    );
    if (og?.[1]) return cleanTitle(og[1]);
    const title = html.match(/<title[^>]*>([^<]+)<\/title>/i);
    if (title?.[1]) return cleanTitle(title[1]);
    return null;
  } catch {
    return null;
  }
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
    sourceUrl: true,
    sourceExternalId: true,
  },
});

const byAsin = new Map();
for (const p of products) {
  const asin = asinOf(p);
  if (!asin) continue;
  if (!byAsin.has(asin)) byAsin.set(asin, []);
  byAsin.get(asin).push(p);
}

console.log(`[titles] products=${products.length} uniqueAsins=${byAsin.size}`);

const asinTitle = new Map();
let fetched = 0;
let failed = 0;
for (const asin of byAsin.keys()) {
  const title = await fetchTitle(asin);
  fetched++;
  if (!title || /captcha|robot|page not found/i.test(title)) {
    failed++;
    console.log(`[titles] FAIL ${asin}`);
    continue;
  }
  asinTitle.set(asin, title);
  console.log(`[titles] ${asin} -> ${title.slice(0, 80)}`);
  await new Promise((r) => setTimeout(r, 400));
}

let updated = 0;
for (const [asin, rows] of byAsin) {
  const title = asinTitle.get(asin);
  if (!title) continue;
  for (const p of rows) {
    if (p.nameEn === title) continue;
    if (APPLY) {
      await prisma.product.update({
        where: { id: p.id },
        data: {
          nameEn: title,
          // Keep localized fields in sync until localize job re-runs
          nameCkb: title,
          nameAr: title,
        },
      });
    }
    updated++;
  }
}

console.log(
  JSON.stringify(
    {
      asins: byAsin.size,
      titled: asinTitle.size,
      failed,
      updated,
      apply: APPLY,
    },
    null,
    2,
  ),
);
if (!APPLY) console.log('[titles] re-run with APPLY=1');
await prisma.$disconnect();
