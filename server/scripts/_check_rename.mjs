import { PrismaClient } from '@prisma/client';
const p = new PrismaClient();
const rows = await p.$queryRawUnsafe(
  `SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY 1`
);
console.log(rows.map((r) => r.tablename).join('\n'));
const cols = await p.$queryRawUnsafe(
  `SELECT table_name, column_name FROM information_schema.columns
   WHERE table_schema='public' AND column_name IN ('sellerId','sellerStaffId','organizationId','userId','orgRoleId','sellerRoleId')
   ORDER BY 1,2`
);
console.log('--- key columns ---');
for (const c of cols) console.log(`${c.table_name}.${c.column_name}`);
await p.$disconnect();
