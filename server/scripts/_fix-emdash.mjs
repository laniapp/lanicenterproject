import { PrismaClient } from '@prisma/client';

const p = new PrismaClient();
const before = await p.$queryRaw`
  SELECT COUNT(*)::int AS c FROM "Product" WHERE "nameEn" LIKE '%—%'
`;
const result = await p.$executeRaw`
  UPDATE "Product"
  SET
    "nameEn" = replace("nameEn", '—', ' - '),
    "nameCkb" = replace("nameCkb", '—', ' - '),
    "nameAr" = replace("nameAr", '—', ' - ')
  WHERE "nameEn" LIKE '%—%'
`;
console.log(JSON.stringify({ before, updated: result }, null, 2));
await p.$disconnect();
