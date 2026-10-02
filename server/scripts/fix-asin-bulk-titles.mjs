/**
 * @deprecated Prefer repair-dropship-titles-bulk.mjs + asin-titles.json (real Amazon og:titles).
 * This file has stale/wrong ASIN→title mappings (e.g. Galaxy Buds on iPhone ASIN).
 * Rewrite bulk-seed titles that used brand+query templates onto the real
 * ASIN product name (color suffix kept). Run on server after asin-bulk seed.
 *
 *   node scripts/fix-asin-bulk-titles.mjs
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const ASIN_TITLE = {
  B09JQMJHXY: 'Apple AirPods Pro (2nd Generation)',
  B08N5WRWNW: 'Echo Dot (5th Gen) Smart Speaker',
  B0BSHF7WHW: 'Fire TV Stick 4K Max',
  B09B8V5QM8: 'Kindle Paperwhite (16 GB)',
  B07ZPKBL9V: 'Anker PowerCore 10000 Portable Charger',
  B08HJZP3YQ: 'Logitech MX Master 3S Wireless Mouse',
  B09G9FPHY6: 'Apple MagSafe Charger',
  B0BDJ279KF: 'Samsung Galaxy Buds FE',
  B08Y1HNB4S: 'Sony WH-1000XM5 Wireless Headphones',
  B09B96TG33: 'Apple AirTag (4 Pack)',
  B07PXGQC1Q: 'Echo Show 5 (2nd Gen)',
  B08C1W5N87: 'Ring Video Doorbell',
  B07FQ4Q7MG: 'Instant Pot Duo 7-in-1',
  B08F7PTF54: 'Ninja Air Fryer',
  B09W27YR2Q: 'Samsung Galaxy Buds2 Pro',
  B0BDHWDR12: 'Apple AirPods Pro 2 (USB-C)',
  B0C33X9QZ7: 'Sony WF-1000XM5 Wireless Earbuds',
  B08CFSZLQ4: 'Fire HD 10 Tablet',
  B0CFSZWQ7K: 'Echo Pop Smart Speaker',
  B09V3KXJPB: 'Kindle Scribe',
};

async function main() {
  let updated = 0;
  for (const [asin, baseTitle] of Object.entries(ASIN_TITLE)) {
    const rows = await prisma.product.findMany({
      where: {
        fulfillmentMode: 'DROPSHIP',
        sourceExternalId: { startsWith: asin },
      },
      select: { id: true, sourceExternalId: true, nameEn: true },
    });
    for (const row of rows) {
      const color =
        String(row.sourceExternalId || '').split('-')[1] || 'Standard';
      const title = `${baseTitle} — ${color}`.slice(0, 180);
      if (row.nameEn === title) continue;
      await prisma.product.update({
        where: { id: row.id },
        data: {
          nameEn: title,
          nameCkb: title,
          nameAr: title,
          summary: JSON.stringify({ en: title, ckb: title, ar: title }),
          brand: baseTitle.split(' ')[0],
        },
      });
      updated++;
    }
    console.log(asin, 'rows', rows.length);
  }
  console.log(JSON.stringify({ updated }, null, 2));
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
