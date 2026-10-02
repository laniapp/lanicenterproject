import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

function normalizeIraqPhone(raw) {
  const digits = String(raw || '').replace(/\D/g, '');
  if (!digits) return null;
  if (digits.startsWith('964') && digits.length >= 12) return digits;
  if (digits.startsWith('07') && digits.length === 11) return `964${digits.slice(1)}`;
  if (digits.startsWith('7') && digits.length === 10) return `964${digits}`;
  return digits.length >= 10 ? digits : null;
}

const input = process.argv[2] || '07723853101';
const newPassword = process.argv[3] || 'Shank1998';
const phone = normalizeIraqPhone(input);

async function main() {
  if (!phone) throw new Error('Invalid phone');
  if (String(newPassword).length < 6) throw new Error('Password too short');

  const candidates = [phone, input, input.replace(/\D/g, '')];
  const buyer = await prisma.buyer.findFirst({
    where: { OR: candidates.map((p) => ({ phone: p })) },
    select: { id: true, phone: true, name: true, email: true, isActive: true },
  });

  if (!buyer) {
    console.error('BUYER_NOT_FOUND', { phone, candidates });
    process.exit(2);
  }

  const passwordHash = await bcrypt.hash(String(newPassword), 12);
  await prisma.buyer.update({
    where: { id: buyer.id },
    data: { passwordHash },
  });

  // Invalidate refresh sessions so old tokens die.
  const revoked = await prisma.buyerRefreshToken.deleteMany({
    where: { buyerId: buyer.id },
  });

  console.log(
    JSON.stringify(
      {
        ok: true,
        id: buyer.id,
        phone: buyer.phone,
        name: buyer.name,
        refreshTokensRevoked: revoked.count,
      },
      null,
      2
    )
  );
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
