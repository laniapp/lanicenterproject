/** One-shot: rename seller display names from pre-Lani branding to Lani Center. */
import { PrismaClient } from '@prisma/client';

const p = new PrismaClient();

async function main() {
  const sellers = await p.seller.findMany({
    take: 30,
    select: { id: true, name: true },
  });
  console.log(JSON.stringify(sellers, null, 2));

  for (const s of sellers) {
    const n = String(s.name || '');
    if (/sana|سانا/i.test(n)) {
      const next = n.replace(/sana\s*center/gi, 'Lani Center').replace(/سانا/g, 'Lani');
      const fixed = /lani/i.test(next) ? next : 'Lani Center';
      await p.seller.update({ where: { id: s.id }, data: { name: fixed } });
      console.log('renamed', s.id, n, '->', fixed);
    }
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await p.$disconnect();
  });
