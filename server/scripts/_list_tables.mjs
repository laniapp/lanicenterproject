import { PrismaClient } from '@prisma/client';
const p = new PrismaClient();
const rows = await p.$queryRawUnsafe(
  "SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename <> '_prisma_migrations' ORDER BY 1"
);
console.log(rows.map((r) => r.tablename).join('\n'));
const inserts = (await import('fs')).readFileSync(
  new URL('../prisma/sql/create_all_tables.sql', import.meta.url),
  'utf8'
);
console.log('\nINSERT in create script?', /\bINSERT\b/i.test(inserts));
await p.$disconnect();
