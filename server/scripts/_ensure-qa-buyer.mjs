import { PrismaClient } from '@prisma/client';
import bcrypt from 'bcryptjs';

const p = new PrismaClient();
const email = 'qa-buyer-smoke@lanicenter.local';
const pass = 'QaSmoke99!';

const hash = await bcrypt.hash(pass, 10);
let b = await p.buyer.findFirst({ where: { email } });
if (!b) {
  b = await p.buyer.create({
    data: {
      email,
      passwordHash: hash,
      name: 'QA Smoke Buyer',
      phone: '+9647700000099',
      isActive: true,
    },
  });
  console.log('created', b.id);
} else {
  b = await p.buyer.update({
    where: { id: b.id },
    data: { passwordHash: hash, isActive: true, name: 'QA Smoke Buyer' },
  });
  console.log('updated', b.id);
}
await p.$disconnect();
