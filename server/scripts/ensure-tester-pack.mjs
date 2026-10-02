/**
 * Idempotent tester pack: admin + supplier (own store) + buyer.
 *
 *   node scripts/ensure-tester-pack.mjs
 *
 * Prints credentials for sharing with external testers.
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';
import bcrypt from 'bcryptjs';

const prisma = new PrismaClient();

const PASS = 'Tester2026!';
const STORE_NAME = 'Lani Tester Store';
const STORE_PHONE = '+9647701110001';

const ADMIN = {
  email: 'tester-admin@lanicenter.com',
  name: 'Tester Admin',
  phone: '+9647701110002',
  role: 'OWNER',
};

const SUPPLIER = {
  email: 'tester-supplier@lanicenter.com',
  name: 'Tester Supplier',
  username: 'tester_supplier',
  phone: '+9647701110003',
};

const BUYER = {
  email: 'tester-buyer@lanicenter.com',
  name: 'Tester Buyer',
  phone: '+9647701110004',
};

async function ensureStore() {
  let seller = await prisma.seller.findFirst({
    where: { name: STORE_NAME },
  });
  if (!seller) {
    seller = await prisma.seller.create({
      data: {
        name: STORE_NAME,
        phone: STORE_PHONE,
        businessType: 'JWMLA_SELLER',
        isActive: true,
      },
    });
    console.log('store created', seller.id);
  } else {
    seller = await prisma.seller.update({
      where: { id: seller.id },
      data: {
        phone: STORE_PHONE,
        isActive: true,
        businessType: seller.businessType || 'JWMLA_SELLER',
      },
    });
    console.log('store updated', seller.id);
  }
  return seller;
}

async function ensureAdmin(hash) {
  const data = {
    email: ADMIN.email,
    passwordHash: hash,
    name: ADMIN.name,
    phone: ADMIN.phone,
    role: ADMIN.role,
    permissions: null,
    mfaEnabled: false,
    mfaSecret: null,
    isActive: true,
  };
  let op = await prisma.platformOperator.findUnique({
    where: { email: ADMIN.email },
  });
  if (!op) {
    op = await prisma.platformOperator.create({ data });
    console.log('admin created', op.id);
  } else {
    op = await prisma.platformOperator.update({
      where: { id: op.id },
      data,
    });
    console.log('admin updated', op.id);
  }
  return op;
}

async function ensureSupplier(hash, sellerId) {
  const data = {
    email: SUPPLIER.email,
    passwordHash: hash,
    name: SUPPLIER.name,
    username: SUPPLIER.username,
    role: 'SUPER_ADMIN',
    mfaEnabled: false,
    mfaSecret: null,
    isActive: true,
    status: 'ACTIVE',
    phoneVerified: true,
    phoneNumber: SUPPLIER.phone,
    sellerId,
  };
  let staff = await prisma.sellerStaff.findFirst({
    where: { email: SUPPLIER.email },
  });
  if (!staff) {
    staff = await prisma.sellerStaff.create({ data });
    console.log('supplier created', staff.id);
  } else {
    staff = await prisma.sellerStaff.update({
      where: { id: staff.id },
      data,
    });
    console.log('supplier updated', staff.id);
  }
  return staff;
}

async function ensureBuyer(hash) {
  const data = {
    email: BUYER.email,
    passwordHash: hash,
    name: BUYER.name,
    phone: BUYER.phone,
    isActive: true,
    mfaEnabled: false,
    mfaSecret: null,
  };
  let buyer = await prisma.buyer.findFirst({ where: { email: BUYER.email } });
  if (!buyer) {
    // phone unique — clear conflict if another buyer holds the tester phone
    const phoneClash = await prisma.buyer.findFirst({
      where: { phone: BUYER.phone, NOT: { email: BUYER.email } },
    });
    if (phoneClash) {
      await prisma.buyer.update({
        where: { id: phoneClash.id },
        data: { phone: `${BUYER.phone}x` },
      });
    }
    buyer = await prisma.buyer.create({ data });
    console.log('buyer created', buyer.id);
  } else {
    buyer = await prisma.buyer.update({
      where: { id: buyer.id },
      data,
    });
    console.log('buyer updated', buyer.id);
  }
  return buyer;
}

try {
  const hash = await bcrypt.hash(PASS, 10);
  const store = await ensureStore();
  const admin = await ensureAdmin(hash);
  const supplier = await ensureSupplier(hash, store.id);
  const buyer = await ensureBuyer(hash);

  console.log('\n=== TESTER PACK (share with testers) ===\n');
  console.log('Password for all three:  ' + PASS);
  console.log('');
  console.log('1) ADMIN app (lanicenter_admin)');
  console.log('   Email:    ' + ADMIN.email);
  console.log('   Role:     OWNER');
  console.log('   Phone:    ' + ADMIN.phone);
  console.log('   Id:       ' + admin.id);
  console.log('');
  console.log('2) SUPPLIER app (lanicenter_supplier)');
  console.log('   Email:    ' + SUPPLIER.email);
  console.log('   Store:    ' + STORE_NAME);
  console.log('   Role:     SUPER_ADMIN (store owner)');
  console.log('   Phone:    ' + SUPPLIER.phone);
  console.log('   StaffId:  ' + supplier.id);
  console.log('   SellerId: ' + store.id);
  console.log('');
  console.log('3) BUYER app (lanicenter)');
  console.log('   Email:    ' + BUYER.email);
  console.log('   Phone:    ' + BUYER.phone);
  console.log('   Id:       ' + buyer.id);
  console.log('');
  console.log('APK downloads:');
  console.log('   Buyer:    https://download.lanicenter.com/download/apk?app=buyer');
  console.log('   (Admin/Supplier: use in-app update or installer SSO link from admin)');
  console.log('');
} catch (err) {
  console.error(err?.message || err);
  process.exit(1);
} finally {
  await prisma.$disconnect();
}
