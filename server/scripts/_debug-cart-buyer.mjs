import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const email = 'qa-buyer-smoke@lanicenter.local';

const buyer = await prisma.buyer.findFirst({
  where: { email },
  select: { id: true, email: true },
});
console.log('buyer', buyer);

const cart = await prisma.cartItem.findMany({
  where: { buyerId: buyer?.id },
  select: { id: true, productId: true, variantId: true, quantity: true },
});
console.log('cart', cart);

const ids = cart.map((c) => c.productId);
const products = await prisma.product.findMany({
  where: { id: { in: ids }, isAvailable: true },
  select: { id: true, isAvailable: true, nameEn: true },
});
console.log('checkout-query', products);

for (const c of cart) {
  const p = await prisma.product.findUnique({
    where: { id: c.productId },
    select: { id: true, isAvailable: true, nameEn: true },
  });
  console.log('row', c.productId, p);
}

await prisma.$disconnect();
