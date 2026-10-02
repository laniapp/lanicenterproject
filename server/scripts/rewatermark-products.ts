#!/usr/bin/env tsx
/**
 * Batch re-apply logo-wordmark.svg watermark to existing product uploads.
 *
 * Usage:
 *   cd server && npx tsx scripts/rewatermark-products.ts
 *   cd server && npx tsx scripts/rewatermark-products.ts --dry-run
 *   cd server && npx tsx scripts/rewatermark-products.ts --seller abc123
 */
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  UPLOADS_ROOT,
  applyProductWatermark,
} from '../src/utils/imageStore.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dryRun = process.argv.includes('--dry-run');
const sellerFilter = (() => {
  const i = process.argv.indexOf('--seller');
  return i >= 0 ? process.argv[i + 1] : null;
})();

const PHOTO_EXT = new Set(['.jpg', '.jpeg', '.webp', '.avif', '.png']);

async function walk(dir: string): Promise<string[]> {
  const out: string[] = [];
  let entries;
  try {
    entries = await fs.readdir(dir, { withFileTypes: true });
  } catch {
    return out;
  }
  for (const e of entries) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) out.push(...(await walk(p)));
    else if (PHOTO_EXT.has(path.extname(e.name).toLowerCase())) out.push(p);
  }
  return out;
}

async function main() {
  const orgRoot = path.join(UPLOADS_ROOT, 'organizations');
  const sellers = sellerFilter
    ? [sellerFilter]
    : await fs.readdir(orgRoot).catch(() => []);

  let processed = 0;
  let skipped = 0;
  let failed = 0;

  for (const sellerId of sellers) {
    const productsDir = path.join(orgRoot, sellerId, 'products');
    const files = await walk(productsDir);
    for (const file of files) {
      try {
        const before = await fs.readFile(file);
        const after = await applyProductWatermark(before);
        if (Buffer.compare(after, before) === 0) {
          skipped++;
          continue;
        }
        if (!dryRun) {
          await fs.writeFile(file, after);
        }
        processed++;
        console.log(`${dryRun ? '[dry-run] ' : ''}watermarked ${file}`);
      } catch (err) {
        failed++;
        console.warn('[rewatermark] skip', file, err);
      }
    }
  }

  console.log(
    JSON.stringify({ dryRun, processed, skipped, failed, sellerFilter }, null, 2),
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
