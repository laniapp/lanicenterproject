import fs from 'fs/promises';
import crypto from 'crypto';
import { prisma } from '../db.js';
import { persistKycImage } from '../utils/kycStore.js';
import { resolveUploadAbsPath } from '../utils/imageStore.js';

/**
 * One-time migrate interim settings idCardFront/Back → SellerKycDocument.
 * Copies bytes into private KYC storage; does not delete settings rows.
 */
export async function migrateIdCardSettingsToKyc(sellerId: string): Promise<{
  migrated: string[];
}> {
  const migrated: string[] = [];
  const existing = await prisma.sellerKycDocument.findMany({
    where: {
      sellerId,
      kind: { in: ['NATIONAL_ID_FRONT', 'NATIONAL_ID_BACK'] },
      status: { not: 'SUPERSEDED' }
    },
    select: { kind: true }
  });
  const have = new Set(existing.map((d) => d.kind));

  const pairs: Array<{ key: string; kind: 'NATIONAL_ID_FRONT' | 'NATIONAL_ID_BACK' }> = [
    { key: 'idCardFront', kind: 'NATIONAL_ID_FRONT' },
    { key: 'idCardBack', kind: 'NATIONAL_ID_BACK' }
  ];

  for (const { key, kind } of pairs) {
    if (have.has(kind)) continue;
    const row = await prisma.setting.findFirst({
      where: {
        OR: [{ key: `seller:${sellerId}:${key}` }, { key: `org:${sellerId}:${key}` }, { key }]
      },
      orderBy: { updatedAt: 'desc' }
    });
    const raw = String(row?.value || '').trim();
    if (!raw) continue;

    let buf: Buffer | null = null;
    if (raw.startsWith('data:image/')) {
      const m = raw.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.+)$/);
      if (m?.[1]) buf = Buffer.from(m[1], 'base64');
    } else {
      const abs = resolveUploadAbsPath(raw);
      if (abs) {
        try {
          buf = await fs.readFile(abs);
        } catch {
          buf = null;
        }
      }
    }
    if (!buf || buf.length < 32) continue;

    try {
      const saved = await persistKycImage({ sellerId, kind, data: buf });
      await prisma.sellerKycDocument.create({
        data: {
          sellerId,
          kind,
          status: 'UPLOADED',
          storageKey: saved.storageKey,
          mimeType: saved.mimeType,
          byteSize: saved.byteSize,
          sha256: saved.sha256 || crypto.createHash('sha256').update(buf).digest('hex')
        }
      });
      migrated.push(kind);
    } catch (err) {
      console.warn('migrateIdCardSettingsToKyc failed', kind, (err as Error)?.message);
    }
  }

  return { migrated };
}
