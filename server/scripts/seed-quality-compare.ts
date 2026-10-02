/**
 * Two identical-named products, same 5 HQ photos: one RAW, one Sharp-optimized.
 *   npx tsx scripts/seed-quality-compare.ts
 */
import 'dotenv/config';
import fs from 'fs/promises';
import path from 'path';
import sharp from 'sharp';
import { PrismaClient } from '@prisma/client';
import {
  optimizeImageBuffer,
  UPLOADS_ROOT,
  toPublicPath,
  sanitizeSellerId,
  unlinkPublicUploads,
} from '../src/utils/imageStore.js';

const prisma = new PrismaClient();
const SELLER = 'c98af141-ad5f-400a-84b2-dc19cd2fec51';
const org = sanitizeSellerId(SELLER);
const dir = path.join(UPLOADS_ROOT, 'organizations', org, 'products');
const srcDir = '/tmp/hq-quality-test';

const NAME = {
  en: 'Quality Compare Sofa',
  ckb: 'سۆفای بەراوردکردنی کوالیتی',
  ar: 'كنبة مقارنة الجودة',
};

async function main() {
  for (let i = 1; i <= 5; i++) {
    await fs.access(path.join(srcDir, `src-${i}.jpg`));
  }

  const old = await prisma.product.findMany({
    where: { sku: { in: ['QUALITY-TEST-RAW', 'QUALITY-TEST-OPT'] } },
    select: { image: true, images: true },
  });
  for (const p of old) {
    const gallery = Array.isArray(p.images) ? (p.images as string[]) : [];
    await unlinkPublicUploads([p.image, ...gallery], SELLER);
  }
  await prisma.product.deleteMany({
    where: { sku: { in: ['QUALITY-TEST-RAW', 'QUALITY-TEST-OPT'] } },
  });

  await fs.mkdir(dir, { recursive: true });

  const rawUrls: string[] = [];
  const optUrls: string[] = [];

  for (let i = 1; i <= 5; i++) {
    const input = await fs.readFile(path.join(srcDir, `src-${i}.jpg`));

    // RAW: full-res high-quality JPEG (no size budget)
    const rawBuf = await sharp(input, { failOn: 'none' })
      .rotate()
      .jpeg({ quality: 95, mozjpeg: true })
      .toBuffer();
    const rawName = `QUALITY-TEST-RAW-${i}.jpg`;
    await fs.writeFile(path.join(dir, rawName), rawBuf);
    rawUrls.push(toPublicPath(`uploads/organizations/${org}/products/${rawName}`));
    const rm = await sharp(rawBuf).metadata();

    // OPT: production Sharp pipeline
    const { buffer, ext } = await optimizeImageBuffer(rawBuf);
    const optName = `QUALITY-TEST-OPT-${i}.${ext}`;
    await fs.writeFile(path.join(dir, optName), buffer);
    optUrls.push(toPublicPath(`uploads/organizations/${org}/products/${optName}`));
    const om = await sharp(buffer).metadata();

    console.log(
      `img ${i}: RAW ${rm.width}x${rm.height} ${(rawBuf.length / 1024).toFixed(0)}KB → OPT ${om.width}x${om.height} ${(buffer.length / 1024).toFixed(0)}KB .${ext}`
    );
  }

  const base = {
    nameEn: NAME.en,
    nameCkb: NAME.ckb,
    nameAr: NAME.ar,
    category: 'Furniture',
    brand: 'Lani Test',
    colors: 'Beige',
    productType: 'Velvet',
    size: '3-seater',
    paidPriceUsd: 499,
    wholesalePriceUsd: 320,
    retailPriceUsd: 499,
    dividerPriceUsd: 280,
    costPriceUsd: 320,
    basePriceUsd: 499,
    wholesaleMoq: 5,
    dividerMoq: 20,
    isAvailable: true,
    stockSuly: 50,
    stockErbil: 0,
    stockReserved: 0,
    sellerId: SELLER,
  };

  await prisma.product.create({
    data: {
      ...base,
      sku: 'QUALITY-TEST-RAW',
      barcode: 'LCQUALITYRAW',
      summary:
        'TEST RAW — HQ Unsplash originals (JPEG q95, full res). Compare with OPT twin.',
      image: rawUrls[0],
      images: rawUrls,
      searchDocument: `${NAME.en} ${NAME.ckb} quality compare raw sofa`.toLowerCase(),
    },
  });

  await prisma.product.create({
    data: {
      ...base,
      sku: 'QUALITY-TEST-OPT',
      barcode: 'LCQUALITYOPT',
      summary:
        'TEST OPT — same HQ photos, Sharp WebP ~1600px. Compare with RAW twin.',
      image: optUrls[0],
      images: optUrls,
      searchDocument: `${NAME.en} ${NAME.ckb} quality compare opt sofa`.toLowerCase(),
    },
  });

  console.log('Done. Same name:', NAME.en);
  console.log('  SKU QUALITY-TEST-RAW  (HQ originals)');
  console.log('  SKU QUALITY-TEST-OPT  (optimized)');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
