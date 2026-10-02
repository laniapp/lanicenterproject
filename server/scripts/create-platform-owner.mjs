/**
 * Create a marketplace PlatformOperator. Never runs at server start.
 *
 *   npm run create-platform-owner -- --email you@company.com --password "secret" --name "Platform Owner" --phone 0770…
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
const name = get('--name') || 'Platform Owner';
const phone = get('--phone') || null;
const role = (get('--role') || 'OWNER').toUpperCase();

if (!email || !password) {
  console.error('Usage: npx tsx scripts/create-platform-owner.mjs --email you@company.com --password "..." [--name "Name"] [--phone "0770…"] [--role OWNER|STAFF]');
  process.exit(1);
}
if (password.length < 6) {
  console.error('Password must be at least 6 characters');
  process.exit(1);
}
if (!['OWNER', 'STAFF'].includes(role)) {
  console.error('role must be OWNER or STAFF');
  process.exit(1);
}

try {
  const existing = await prisma.platformOperator.findUnique({ where: { email: email.toLowerCase() } });
  if (existing) {
    const updated = await prisma.platformOperator.update({
      where: { id: existing.id },
      data: {
        name,
        phone,
        passwordHash: await bcrypt.hash(password, 10),
        role,
        isActive: true
      }
    });
    console.log(`Updated PlatformOperator ${updated.role}: ${updated.email} (${updated.id}) phone=${updated.phone || '—'}`);
  } else {
    const user = await prisma.platformOperator.create({
      data: {
        email: email.toLowerCase(),
        name,
        phone,
        passwordHash: await bcrypt.hash(password, 10),
        role
      }
    });
    console.log(`Created PlatformOperator ${user.role}: ${user.email} (${user.id}) phone=${user.phone || '—'}`);
  }
  console.log('Sign in at /login/staff');
} catch (err) {
  console.error(err?.message || err);
  process.exit(1);
} finally {
  await prisma.$disconnect();
}
