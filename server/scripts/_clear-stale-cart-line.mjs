import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const staleProductId = '285c2dda-c032-4e34-a804-99769b1fd5ae';
const res = await prisma.cartItem.deleteMany({ where: { productId: staleProductId } });
console.log(JSON.stringify({ deletedStaleCartLines: res.count }));
await prisma.$disconnect();
