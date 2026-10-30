import fs from 'node:fs/promises';
import sharp from 'sharp';
import { prisma } from '../db.js';
import { productLaneAnd } from './dataLane.js';
import { resolveUploadAbsPath } from '../utils/imageStore.js';

const hashCache = new Map<string, bigint>();

function hamming(a: bigint, b: bigint): number {
  let x = a ^ b;
  let n = 0;
  while (x) {
    n += Number(x & 1n);
    x >>= 1n;
  }
  return n;
}

/** 8x8 difference hash. Same photo of a product clusters; unrelated photos do not. */
export async function dHash(buf: Buffer): Promise<bigint | null> {
  try {
    const raw = await sharp(buf, { failOn: 'none' })
      .rotate()
      .grayscale()
      .resize(9, 8, { fit: 'fill' })
      .raw()
      .toBuffer();
    if (raw.length < 72) return null;
    let bits = 0n;
    for (let y = 0; y < 8; y++) {
      for (let x = 0; x < 8; x++) {
        const left = raw[y * 9 + x] ?? 0;
        const right = raw[y * 9 + x + 1] ?? 0;
        if (left > right) bits |= 1n << BigInt(y * 8 + x);
      }
    }
    return bits;
  } catch {
    return null;
  }
}

async function hashStoredImage(publicPath: string): Promise<bigint | null> {
  const key = publicPath.split('?')[0];
  const hit = hashCache.get(key);
  if (hit != null) return hit;
  const abs = resolveUploadAbsPath(key);
  if (!abs) return null;
  try {
    const buf = await fs.readFile(abs);
    const hash = await dHash(buf);
    if (hash != null) hashCache.set(key, hash);
    return hash;
  } catch {
    return null;
  }
}

export async function rankProductsByPhoto(opts: {
  image: Buffer;
  lane: string;
  take?: number;
}): Promise<any[]> {
  const query = await dHash(opts.image);
  if (query == null) return [];
  const rows = await (prisma as any).product.findMany({
    where: {
      isAvailable: true,
      image: { not: null },
      AND: [productLaneAnd(opts.lane as any)],
    },
    include: { variants: { take: 1, orderBy: { createdAt: 'asc' } } },
    orderBy: { updatedAt: 'desc' },
    take: 180,
  });
  const scored: { row: any; dist: number }[] = [];
  for (const row of rows as any[]) {
    const path = String(row.variants?.[0]?.imageUrl || row.image || '').trim();
    if (!path) continue;
    const hash = await hashStoredImage(path);
    if (hash == null) continue;
    scored.push({ row, dist: hamming(query, hash) });
  }
  scored.sort((a, b) => a.dist - b.dist);
  const close = scored.filter((s) => s.dist <= 22);
  const picked = (close.length ? close : []).slice(0, opts.take ?? 12);
  return picked.map((s) => s.row);
}
