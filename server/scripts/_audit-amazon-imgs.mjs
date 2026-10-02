#!/usr/bin/env node
/** Count how many catalog Amazon image URLs are real JPEGs vs 43-byte GIF stubs. */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const SAMPLE = Number(process.env.SAMPLE || 40);
const UA =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

async function classify(url, withUa) {
  const headers = withUa
    ? { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' }
    : { Accept: 'image/*,*/*;q=0.8' };
  try {
    const r = await fetch(url, { method: 'GET', redirect: 'follow', headers });
    const buf = Buffer.from(await r.arrayBuffer());
    const jpeg = buf[0] === 0xff && buf[1] === 0xd8;
    const gif = buf[0] === 0x47 && buf[1] === 0x49;
    return { status: r.status, bytes: buf.length, jpeg, gif };
  } catch (e) {
    return { error: String(e.message || e) };
  }
}

const rows = await prisma.product.findMany({
  where: {
    isAvailable: true,
    image: { contains: 'media-amazon.com' },
  },
  select: { id: true, nameEn: true, image: true, sourceExternalId: true },
  take: SAMPLE,
  orderBy: { createdAt: 'desc' },
});

let okUa = 0;
let badUa = 0;
let okBare = 0;
let badBare = 0;
for (const row of rows) {
  const bare = await classify(row.image, false);
  const ua = await classify(row.image, true);
  if (bare.jpeg && bare.bytes > 500) okBare++;
  else badBare++;
  if (ua.jpeg && ua.bytes > 500) okUa++;
  else badUa++;
  if (!(ua.jpeg && ua.bytes > 500) || !(bare.jpeg && bare.bytes > 500)) {
    console.log(
      JSON.stringify({
        name: row.nameEn,
        asin: row.sourceExternalId,
        bare,
        ua,
      }),
    );
  }
}
console.log(JSON.stringify({ sample: rows.length, okBare, badBare, okUa, badUa }, null, 2));
await prisma.$disconnect();
