/**
 * TEST-lane QA smoke accounts for Honor device injection (lani_qa_token).
 * Emails must match QaSmokeLaunch: @lanicenter.local + qa- + -smoke.
 */
import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const PASS = 'QaSmoke99!';

async function main() {
  const hash = await bcrypt.hash(PASS, 10);
  const seller = await prisma.seller.findFirst({ where: { dataLane: 'TEST' } });
  if (!seller) throw new Error('No TEST seller — run seed-publish-lanes first');

  const staffEmail = 'qa-supplier-smoke@lanicenter.local';
  const staffData = {
    email: staffEmail,
    name: 'QA Supplier Smoke',
    username: 'qa_supplier_smoke',
    passwordHash: hash,
    role: 'SUPER_ADMIN',
    isActive: true,
    status: 'ACTIVE',
    phoneVerified: true,
    phoneNumber: '+9647702000099',
    sellerId: seller.id,
    mfaEnabled: false,
    mfaSecret: null
  };
  const existing = await prisma.sellerStaff.findFirst({ where: { email: staffEmail } });
  if (existing) await prisma.sellerStaff.update({ where: { id: existing.id }, data: staffData });
  else await prisma.sellerStaff.create({ data: staffData });

  const adminEmail = 'qa-admin-smoke@lanicenter.local';
  const opData = {
    email: adminEmail,
    name: 'QA Admin Smoke',
    phone: '+9647702000098',
    passwordHash: hash,
    role: 'OWNER',
    isActive: true,
    dataLane: 'TEST'
  };
  const op = await prisma.platformOperator.findUnique({ where: { email: adminEmail } });
  if (op) await prisma.platformOperator.update({ where: { id: op.id }, data: opData });
  else await prisma.platformOperator.create({ data: opData });

  console.log('OK', { staffEmail, adminEmail, sellerId: seller.id, password: PASS });
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());

