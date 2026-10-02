import { PrismaClient } from '@prisma/client';

const p = new PrismaClient();
try {
  const avail = await p.product.findMany({
    where: { isAvailable: true },
    take: 8,
    orderBy: { createdAt: 'desc' },
    select: {
      nameEn: true,
      sourceStore: true,
      sourceUrl: true,
      image: true,
      videoUrl: true,
      fulfillmentMode: true,
    },
  });
  const placehold = await p.product.count({
    where: { image: { contains: 'placehold.co' } },
  });
  const unavailableDropship = await p.product.count({
    where: { fulfillmentMode: 'DROPSHIP', isAvailable: false },
  });
  const availableDropship = await p.product.count({
    where: { fulfillmentMode: 'DROPSHIP', isAvailable: true },
  });
  const byStore = await p.product.groupBy({
    by: ['sourceStore'],
    _count: { _all: true },
  });
  console.log(
    JSON.stringify(
      {
        availSample: avail,
        placehold,
        unavailableDropship,
        availableDropship,
        byStore,
      },
      null,
      2,
    ),
  );
} finally {
  await p.$disconnect();
}
