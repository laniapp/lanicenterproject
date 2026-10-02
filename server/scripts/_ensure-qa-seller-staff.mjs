/**
 * Idempotent QA seller staff for supplier API/device smokes.
 *   node scripts/_ensure-qa-seller-staff.mjs
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';
import bcrypt from 'bcryptjs';

const prisma = new PrismaClient();
const email = 'qa-supplier-smoke@lanicenter.local';
const pass = 'QaSmoke99!';

async function resolveDropshipSeller() {
  let seller = await prisma.seller.findFirst({
    where: { name: 'Lani Dropship' },
    select: { id: true, name: true },
  });
  if (seller) return seller;
  seller = await prisma.seller.findFirst({
    where: { isActive: true },
    orderBy: { createdAt: 'asc' },
    select: { id: true, name: true },
  });
  return seller;
}

const hash = await bcrypt.hash(pass, 10);
const seller = await resolveDropshipSeller();
if (!seller) {
  console.error('No seller tenant found.');
  process.exit(1);
}

const data = {
  email,
  passwordHash: hash,
  name: 'QA Smoke Supplier',
  username: 'qa_supplier_smoke',
  role: 'SUPER_ADMIN',
  mfaEnabled: false,
  mfaSecret: null,
  isActive: true,
  status: 'ACTIVE',
  phoneVerified: true,
  phoneNumber: '+9647700000088',
  sellerId: seller.id,
};

let staff = await prisma.sellerStaff.findFirst({ where: { email } });
if (!staff) {
  staff = await prisma.sellerStaff.create({ data });
  console.log('created', staff.id, 'seller', seller.name);
} else {
  staff = await prisma.sellerStaff.update({
    where: { id: staff.id },
    data,
  });
  console.log('updated', staff.id, 'seller', seller.name);
}

await prisma.$disconnect();
