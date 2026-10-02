/**
 * Idempotent QA platform operator for admin API/device smokes.
 *   node scripts/_ensure-qa-platform-operator.mjs
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';
import bcrypt from 'bcryptjs';

const prisma = new PrismaClient();
const email = 'qa-admin-smoke@lanicenter.local';
const pass = 'QaSmoke99!';

const hash = await bcrypt.hash(pass, 10);
const data = {
  email,
  passwordHash: hash,
  name: 'QA Smoke Admin',
  phone: '+9647700000077',
  role: 'OWNER',
  permissions: null,
  mfaEnabled: false,
  mfaSecret: null,
  isActive: true,
};

let op = await prisma.platformOperator.findUnique({ where: { email } });
if (!op) {
  op = await prisma.platformOperator.create({ data });
  console.log('created', op.id);
} else {
  op = await prisma.platformOperator.update({
    where: { id: op.id },
    data,
  });
  console.log('updated', op.id);
}

await prisma.$disconnect();
