import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const result = await prisma.$executeRawUnsafe(`
  UPDATE seller_staff
  SET status = 'PERM_BANNED',
      "isActive" = false,
      "bannedAt" = COALESCE("bannedAt", NOW()),
      "banReason" = COALESCE("banReason", 'Migrated from inactive account')
  WHERE "isActive" = false AND status = 'ACTIVE'
`);

console.log('Migrated inactive staff rows:', result);
await prisma.$disconnect();
