#!/usr/bin/env node
/**
 * Bulk-set dropship titles by remirrored image ASIN (one updateMany per ASIN).
 * Linux-native — no API deploy required. Reads server/scripts/asin-titles.json.
 *
 *   APPLY=1 node scripts/repair-dropship-titles-bulk.mjs
 *   DRY_RUN=1 node scripts/repair-dropship-titles-bulk.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const APPLY = process.env.APPLY === '1';
const DRY_RUN = process.env.DRY_RUN === '1' || !APPLY;
const mapPath = path.join(__dirname, 'asin-titles.json');

if (!fs.existsSync(mapPath)) {
  console.error('[bulk-titles] missing', mapPath);
  process.exit(1);
}

const raw = JSON.parse(fs.readFileSync(mapPath, 'utf8').replace(/^\uFEFF/, ''));
const titles = new Map(
  Object.entries(raw)
    .map(([k, v]) => [String(k).trim().toUpperCase(), String(v || '').trim()])
    .filter(([asin, title]) => /^[A-Z0-9]{10}$/.test(asin) && title),
);

const prisma = new PrismaClient();
const perAsin = {};
let totalMatched = 0;
let totalUpdated = 0;

for (const [asin, title] of titles) {
  const needle = `amz-${asin.toLowerCase()}-`;
  const where = {
    fulfillmentMode: 'DROPSHIP',
    isAvailable: true,
    OR: [
      { image: { contains: needle, mode: 'insensitive' } },
      { sourceExternalId: { equals: asin, mode: 'insensitive' } },
      { sourceExternalId: { startsWith: asin, mode: 'insensitive' } },
    ],
  };
  const matched = await prisma.product.count({ where });
  perAsin[asin] = { matched, updated: 0 };
  totalMatched += matched;
  if (!matched || DRY_RUN) continue;

  const result = await prisma.product.updateMany({
    where: { ...where, NOT: { nameEn: title } },
    data: { nameEn: title, nameCkb: title, nameAr: title },
  });
  const updated = Number(result?.count ?? 0);
  perAsin[asin].updated = updated;
  totalUpdated += updated;
  console.log(`[bulk-titles] ${asin} matched=${matched} updated=${updated}`);
}

console.log(
  JSON.stringify(
    {
      dryRun: DRY_RUN,
      asins: titles.size,
      totalMatched,
      totalUpdated,
      perAsin,
    },
    null,
    2,
  ),
);
if (DRY_RUN) console.log('[bulk-titles] re-run with APPLY=1');
await prisma.$disconnect();
