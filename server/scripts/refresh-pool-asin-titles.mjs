#!/usr/bin/env node
/**
 * Refresh asin-titles.json for pool ASINs via Amazon og:title (skips junk cached entries).
 *
 *   node scripts/refresh-pool-asin-titles.mjs
 *   APPLY=1 node scripts/refresh-pool-asin-titles.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const POOL = path.join(__dirname, 'data/asin-bulk-catalog.json');
const OUT = path.join(__dirname, 'asin-titles.json');
const APPLY = process.env.APPLY === '1';
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

function cleanTitle(raw) {
  return String(raw || '')
    .replace(/\s+/g, ' ')
    .replace(/^Amazon\.com\s*:\s*/i, '')
    .replace(/\s*:\s*Amazon\.com.*$/i, '')
    .replace(/\s*\|\s*Amazon.*$/i, '')
    .replace(/\s*:\s*Cell Phones.*$/i, '')
    .replace(/\s*:\s*Electronics\s*$/i, '')
    .replace(/&amp;/g, '&')
    .trim()
    .slice(0, 110);
}

function isGoodTitle(title, asin) {
  const t = cleanTitle(title);
  if (t.length < 24) return false;
  if (t.includes(asin)) return false;
  if (/\b(Electronics|Kitchen|Home|Beauty|Sports|Toys|Books|Office|Smart Home)\s*[—–-]\s*B0/i.test(t)) {
    return false;
  }
  if (/^Amazon\s/i.test(t) && t.length < 40) return false;
  return true;
}

async function fetchOgTitle(asin) {
  for (const host of ['www.amazon.com', 'www.amazon.ae']) {
    try {
      const r = await fetch(`https://${host}/dp/${asin}`, {
        headers: { 'User-Agent': UA, 'Accept-Language': 'en-US,en;q=0.9' },
        redirect: 'follow',
      });
      if (!r.ok) continue;
      const html = await r.text();
      const m =
        html.match(/property="og:title"\s+content="([^"]+)"/i) ||
        html.match(/content="([^"]+)"\s+property="og:title"/i);
      const t = m ? cleanTitle(m[1]) : null;
      if (t && isGoodTitle(t, asin)) return t;
    } catch {
      /* try next host */
    }
  }
  return null;
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function main() {
  const pool = JSON.parse(fs.readFileSync(POOL, 'utf8'));
  const asins = [...new Set((pool.items || []).map((i) => String(i.asin || '').toUpperCase()).filter(Boolean))];
  const map = {};
  try {
    Object.assign(map, JSON.parse(fs.readFileSync(OUT, 'utf8')));
  } catch {
    /* fresh */
  }

  console.log(`[titles] refreshing ${asins.length} pool ASINs…`);
  let updated = 0;
  for (const asin of asins.sort()) {
    const cached = map[asin];
    if (cached && isGoodTitle(cached, asin)) {
      console.log(`[keep] ${asin}`);
      continue;
    }
    const title = await fetchOgTitle(asin);
    if (title) {
      map[asin] = title;
      updated++;
      console.log(`[ok] ${asin} -> ${title.slice(0, 70)}…`);
    } else {
      const seed = (pool.items || []).find((i) => String(i.asin).toUpperCase() === asin);
      const fallback = seed ? cleanTitle(String(seed.title).replace(/\s*[—–-]\s+(Black|White|Silver|Blue|Red|Green|Gold|Rose Gold|Navy|Grey|Gray|Pink|Purple|Brown|Beige|Multicolor|Graphite|Midnight|Starlight|Space Gray|Deep Purple|Product Red|Natural Titanium|Blue Titanium|White Titanium|Black Titanium|Desert Titanium)\s*$/i, '')) : null;
      if (fallback && isGoodTitle(fallback, asin)) {
        map[asin] = fallback;
        console.log(`[seed] ${asin} -> ${fallback.slice(0, 70)}…`);
      } else {
        console.log(`[miss] ${asin}`);
      }
    }
    await sleep(450);
  }

  console.log(JSON.stringify({ asins: asins.length, updated, mapSize: Object.keys(map).length }, null, 2));
  if (!APPLY) {
    console.log('Set APPLY=1 to write', OUT);
    return;
  }
  if (Object.keys(map).length === 0) {
    console.error('[titles] refusing to write empty map');
    process.exit(1);
  }
  fs.writeFileSync(OUT, JSON.stringify(map, null, 2));
  console.log('[titles] saved', OUT);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
