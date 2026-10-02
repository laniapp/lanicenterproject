/**
 * One-shot: move flat uploads/{kind}/ files into
 * uploads/organizations/{sellerId}/{kind}/ and rewrite Product.image / User.avatarUrl.
 *
 * Usage: node --import tsx scripts/migrate-uploads-to-orgs.mjs
 */
import fs from 'fs/promises';
import path from 'path';
import { fileURLToPath } from 'url';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC = path.join(__dirname, '../public');
const UPLOADS = path.join(PUBLIC, 'uploads');

async function moveIfExists(relFrom, relTo) {
  const from = path.join(PUBLIC, relFrom.replace(/^\//, ''));
  const to = path.join(PUBLIC, relTo.replace(/^\//, ''));
  try {
    await fs.access(from);
  } catch {
    return false;
  }
  await fs.mkdir(path.dirname(to), { recursive: true });
  try {
    await fs.rename(from, to);
  } catch {
    await fs.copyFile(from, to);
    await fs.unlink(from).catch(() => {});
  }
  return true;
}

function toRel(publicUrl) {
  const raw = String(publicUrl || '');
  const idx = raw.indexOf('/uploads/');
  if (idx === -1) return null;
  return raw.slice(idx + 1);
}

async function main() {
  const products = await prisma.product.findMany({
    where: { image: { not: null }, sellerId: { not: null } },
    select: { id: true, image: true, sellerId: true, sku: true }
  });

  let moved = 0;
  for (const p of products) {
    const rel = toRel(p.image);
    if (!rel || rel.includes('/organizations/')) continue;
    const base = path.posix.basename(rel);
    const dest = `uploads/organizations/${p.sellerId}/products/${base}`;
    const ok = await moveIfExists(rel, dest);
    if (ok) {
      await prisma.product.update({
        where: { id: p.id },
        data: { image: `/${dest}` }
      });
      moved += 1;
      console.log('product', p.sku, '→', dest);
    }
  }

  const staff = await prisma.sellerStaff.findMany({
    where: { avatarUrl: { not: null }, sellerId: { not: null } },
    select: { id: true, avatarUrl: true, sellerId: true }
  });
  for (const u of staff) {
    const rel = toRel(u.avatarUrl);
    if (!rel || rel.includes('/organizations/')) continue;
    const base = path.posix.basename(rel);
    const dest = `uploads/organizations/${u.sellerId}/avatars/${base}`;
    const ok = await moveIfExists(rel, dest);
    if (ok) {
      await prisma.sellerStaff.update({
        where: { id: u.id },
        data: { avatarUrl: `/${dest}` }
      });
      moved += 1;
      console.log('avatar', u.id, '→', dest);
    }
  }

  console.log('Done. Moved/rewrote', moved, 'files.');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
