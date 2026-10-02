import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const id = process.argv[2] || 'edb81eb1-2166-452b-af72-7edae4bea222';

const row = await prisma.product.findUnique({
  where: { id },
  select: {
    id: true,
    isAvailable: true,
    fulfillmentMode: true,
    sellerId: true,
    nameEn: true,
    seller: { select: { name: true, isActive: true } },
    variants: { select: { id: true, isAvailable: true, stock: true }, take: 3 },
  },
});
console.log(JSON.stringify(row, null, 2));
await prisma.$disconnect();
