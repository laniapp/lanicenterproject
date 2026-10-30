#!/usr/bin/env node
/**
 * Idempotent: flip TEST-lane actors to PUBLIC. dataLane column kept.
 * Products inherit lane via seller.dataLane.
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function flip(model, label) {
  const result = await model.updateMany({
    where: { dataLane: 'TEST' },
    data: { dataLane: 'PUBLIC' },
  });
  console.log(`[lane] ${label}: ${result.count} TEST → PUBLIC`);
  return result.count;
}

async function main() {
  let total = 0;
  total += await flip(prisma.buyer, 'Buyer');
  total += await flip(prisma.seller, 'Seller');
  try {
    total += await flip(prisma.platformOperator, 'PlatformOperator');
  } catch (e) {
    console.warn('[lane] PlatformOperator skip', e?.message || e);
  }

  const publicSellers = await prisma.seller.count({ where: { dataLane: 'PUBLIC' } });
  const publicProducts = await prisma.product.count({
    where: { seller: { is: { dataLane: 'PUBLIC' } }, isAvailable: true },
  });
  console.log(`[lane] done flipped≈${total} publicSellers=${publicSellers} activePublicProducts=${publicProducts}`);
}

main()
  .catch((e) => { console.error(e); process.exitCode = 1; })
  .finally(() => prisma.$disconnect());
