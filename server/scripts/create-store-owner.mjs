/**
 * Create the first store owner (SUPER_ADMIN). Never runs at server start.
 *
 * Usage:
 *   npm run create-owner -- --email you@example.com --password "secret" --name "Owner"
 *   npm run create-owner -- --email you@example.com --password "secret" --name "Owner" --org "My Store"
 *
 * Then sign in at /login. Add more staff from Admins in the app.
 */
import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const args = process.argv.slice(2);
const get = (flag) => {
  const i = args.indexOf(flag);
  if (i < 0 || i + 1 >= args.length) return null;
  const parts = [];
  for (let j = i + 1; j < args.length; j++) {
    if (String(args[j]).startsWith('--')) break;
    parts.push(String(args[j]));
  }
  return parts.join(' ').trim() || null;
};

const email = get('--email');
const password = get('--password');
const name = get('--name') || 'Owner';
const orgName = get('--org');

if (!email || !password) {
  console.error('Usage: npm run create-owner -- --email you@example.com --password "..." [--name "Owner"] [--org "Store Name"]');
  process.exit(1);
}
if (password.length < 6) {
  console.error('Password must be at least 6 characters');
  process.exit(1);
}

try {
  const existing = await prisma.sellerStaff.findUnique({ where: { email: email.toLowerCase() } });
  if (existing) {
    console.error(`Email already in use: ${email}`);
    process.exit(1);
  }

  let org = await prisma.seller.findFirst({ orderBy: { createdAt: 'asc' } });
  if (!org) {
    const label = orgName || 'My Store';
    org = await prisma.seller.create({
      data: {
        name: label,
        businessType: 'MWFRED_SELLER',
        phone: '07700000000'
      }
    });
    console.log(`Created organization: ${org.name} (${org.id})`);
  } else if (orgName && org.name !== orgName) {
    console.log(`Using existing organization: ${org.name} (${org.id}) — ignoring --org`);
  } else {
    console.log(`Using existing organization: ${org.name} (${org.id})`);
  }

  const user = await prisma.sellerStaff.create({
    data: {
      email: email.toLowerCase(),
      name,
      passwordHash: await bcrypt.hash(password, 10),
      role: 'SUPER_ADMIN',
      sellerId: org.id
    }
  });

  console.log(`Created store owner SUPER_ADMIN: ${user.email} (${user.id})`);
  console.log('Sign in at /login with that email and password.');
} catch (err) {
  console.error(err?.message || err);
  process.exit(1);
} finally {
  await prisma.$disconnect();
}
