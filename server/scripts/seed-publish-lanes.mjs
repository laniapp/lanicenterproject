/**
 * Seed after wipe: shared platform categories + TEST accounts + PUBLIC admin.
 *
 *   npx tsx scripts/seed-publish-lanes.mjs
 *
 * Credentials (lane):
 *   test-admin@lanicenter.com / TestAdmin!2026     (TEST OWNER)
 *   test-supplier@lanicenter.com / TestSupplier!2026 (TEST seller SUPER_ADMIN)
 *   test-buyer@lanicenter.com / TestBuyer!2026     (TEST buyer)
 *   admin@lanicenter.com / Admin!2026              (PUBLIC OWNER)
 */
import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';
import {
  ensurePlatformTaxonomy,
  seedStandardCategoriesForSeller
} from '../src/services/categoryTaxonomy.js';

const prisma = new PrismaClient();

const ACCOUNTS = {
  testAdmin: {
    email: 'test-admin@lanicenter.com',
    password: 'TestAdmin!2026',
    name: 'Test Admin',
    phone: '+9647702000001',
    lane: 'TEST'
  },
  publicAdmin: {
    email: 'admin@lanicenter.com',
    password: 'Admin!2026',
    name: 'Public Admin',
    phone: '+9647702000002',
    lane: 'PUBLIC'
  },
  supplier: {
    email: 'test-supplier@lanicenter.com',
    password: 'TestSupplier!2026',
    name: 'Test Supplier',
    username: 'test_supplier',
    phone: '+9647702000003',
    storeName: 'Test Lane Store',
    storePhone: '+9647702000010',
    lane: 'TEST'
  },
  buyer: {
    email: 'test-buyer@lanicenter.com',
    password: 'TestBuyer!2026',
    name: 'Test Buyer',
    phone: '+9647702000004',
    lane: 'TEST'
  }
};

async function upsertOperator(spec) {
  const hash = await bcrypt.hash(spec.password, 10);
  const email = spec.email.toLowerCase();
  const data = {
    email,
    name: spec.name,
    phone: spec.phone,
    passwordHash: hash,
    role: 'OWNER',
    isActive: true,
    dataLane: spec.lane
  };
  const existing = await prisma.platformOperator.findUnique({ where: { email } });
  if (existing) {
    return prisma.platformOperator.update({ where: { id: existing.id }, data });
  }
  return prisma.platformOperator.create({ data });
}

async function upsertTestSeller() {
  const { supplier } = ACCOUNTS;
  let seller = await prisma.seller.findFirst({
    where: { name: supplier.storeName, dataLane: 'TEST' }
  });
  if (!seller) {
    seller = await prisma.seller.create({
      data: {
        name: supplier.storeName,
        phone: supplier.storePhone,
        businessType: 'JWMLA_SELLER',
        isActive: true,
        dataLane: 'TEST'
      }
    });
  } else {
    seller = await prisma.seller.update({
      where: { id: seller.id },
      data: {
        phone: supplier.storePhone,
        isActive: true,
        dataLane: 'TEST'
      }
    });
  }

  const hash = await bcrypt.hash(supplier.password, 10);
  const email = supplier.email.toLowerCase();
  const staffData = {
    email,
    name: supplier.name,
    username: supplier.username,
    passwordHash: hash,
    role: 'SUPER_ADMIN',
    mfaEnabled: false,
    mfaSecret: null,
    isActive: true,
    status: 'ACTIVE',
    phoneVerified: true,
    phoneNumber: supplier.phone,
    sellerId: seller.id
  };
  const existing = await prisma.sellerStaff.findFirst({ where: { email } });
  if (existing) {
    await prisma.sellerStaff.update({ where: { id: existing.id }, data: staffData });
  } else {
    await prisma.sellerStaff.create({ data: staffData });
  }
  return seller;
}

async function upsertBuyer() {
  const { buyer } = ACCOUNTS;
  const hash = await bcrypt.hash(buyer.password, 10);
  const email = buyer.email.toLowerCase();
  const data = {
    email,
    name: buyer.name,
    phone: buyer.phone,
    passwordHash: hash,
    isActive: true,
    dataLane: 'TEST'
  };
  const existing = await prisma.buyer.findFirst({
    where: { OR: [{ email }, { phone: buyer.phone }] }
  });
  if (existing) {
    return prisma.buyer.update({ where: { id: existing.id }, data });
  }
  return prisma.buyer.create({ data });
}

async function seedOptionalTestProduct(sellerId) {
  const existing = await prisma.product.findFirst({
    where: { sellerId, nameEn: 'Test Lane Sample Widget' }
  });
  if (existing) return existing;
  return prisma.product.create({
    data: {
      sellerId,
      nameEn: 'Test Lane Sample Widget',
      nameCkb: 'بەرهەمی تاقیکردنەوە',
      nameAr: 'منتج اختبار',
      category: 'Test',
      brand: 'LaniTest',
      isAvailable: true,
      salePrice: 15000,
      listPrice: 20000,
      condition: 'NEW',
      variants: {
        create: [
          {
            sku: `TEST-SAMPLE-${Date.now().toString(36).toUpperCase()}`,
            attributes: {},
            retailPrice: 15000,
            stock: 50,
            isAvailable: true
          }
        ]
      }
    }
  });
}

async function main() {
  console.log('=== seed-publish-lanes ===');

  console.log('Platform category taxonomy…');
  await ensurePlatformTaxonomy();
  const seeded = await seedStandardCategoriesForSeller(null);
  const catCount = await prisma.category.count({ where: { sellerId: null } });
  console.log(
    `  categories (platform): ${catCount} (created=${seeded.created} skipped=${seeded.skipped})`
  );

  const testAdmin = await upsertOperator(ACCOUNTS.testAdmin);
  console.log(`TEST admin: ${testAdmin.email} (${testAdmin.id})`);

  const publicAdmin = await upsertOperator(ACCOUNTS.publicAdmin);
  console.log(`PUBLIC admin: ${publicAdmin.email} (${publicAdmin.id})`);

  const seller = await upsertTestSeller();
  console.log(`TEST seller: ${seller.name} (${seller.id})`);

  const buyer = await upsertBuyer();
  console.log(`TEST buyer: ${buyer.email} (${buyer.id})`);

  const product = await seedOptionalTestProduct(seller.id);
  console.log(`TEST sample product: ${product.id}`);

  console.log('\nCredentials:');
  console.log(`  Admin OWNER (TEST)   ${ACCOUNTS.testAdmin.email} / ${ACCOUNTS.testAdmin.password}`);
  console.log(`  Supplier (TEST)      ${ACCOUNTS.supplier.email} / ${ACCOUNTS.supplier.password}`);
  console.log(`  Buyer (TEST)         ${ACCOUNTS.buyer.email} / ${ACCOUNTS.buyer.password}`);
  console.log(`  Admin OWNER (PUBLIC) ${ACCOUNTS.publicAdmin.email} / ${ACCOUNTS.publicAdmin.password}`);
}

main()
  .catch((err) => {
    console.error(err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
