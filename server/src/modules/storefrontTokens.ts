import crypto from 'crypto';
import jwt from 'jsonwebtoken';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import {
  BUYER_ACCESS_TTL,
  BUYER_ACCESS_TTL_SEC,
  BUYER_REFRESH_DAYS,
} from '../config/sessionTtl.js';
import { parseDataLane } from '../services/dataLane.js';
import { accountIsBanned } from '../services/deviceBan.js';
import { passwordSessionStamp } from '../middleware/sessionCookies.js';

const DAY_MS = 24 * 60 * 60 * 1000;

/** Login/refresh payload when the account is inside the 30-day deletion window. */
export function deletionPendingPayload(buyer: {
  id: string;
  deletionRequestedAt?: Date | string | null;
  deletionEffectiveAt?: Date | string | null;
}) {
  const requested = (buyer as any).deletionRequestedAt;
  if (!requested) return null;
  const effective = (buyer as any).deletionEffectiveAt
    ? new Date((buyer as any).deletionEffectiveAt)
    : new Date(new Date(requested).getTime() + 30 * DAY_MS);
  if (effective.getTime() <= Date.now()) {
    throw Object.assign(new Error('Account deletion is due.'), {
      status: 403,
      errorKey: 'err_account_deletion_due',
    });
  }
  const resumeToken = jwt.sign(
    { typ: 'buyer_deletion_resume', buyerId: buyer.id },
    ENV.JWT_SECRET,
    { expiresIn: '30m' }
  );
  return {
    deletionPending: true as const,
    deletionEffectiveAt: effective.toISOString(),
    resumeToken,
  };
}

export async function issueBuyerTokens(buyer: {
  id: string;
  email?: string | null;
  phone?: string | null;
  name: string;
  mfaEnabled?: boolean;
  dataLane?: string | null;
  passwordHash?: string | null;
  deletionRequestedAt?: Date | string | null;
  deletionEffectiveAt?: Date | string | null;
}) {
  if (await accountIsBanned('buyer', buyer.id)) return { deviceBanned: true as const };
  const pending = deletionPendingPayload(buyer);
  if (pending) return pending;
  const dataLane = parseDataLane(buyer.dataLane);
  const accessToken = jwt.sign(
    {
      typ: 'buyer',
      buyerId: buyer.id,
      role: 'BUYER',
      dataLane,
      pwd: passwordSessionStamp(String(buyer.passwordHash || '')),
    },
    ENV.JWT_SECRET,
    { expiresIn: BUYER_ACCESS_TTL }
  );

  const refreshRaw = crypto.randomBytes(48).toString('hex');
  const tokenHash = crypto.createHash('sha256').update(refreshRaw).digest('hex');
  const expiresAt = new Date(Date.now() + BUYER_REFRESH_DAYS * 24 * 60 * 60 * 1000);

  await prisma.buyerRefreshToken.create({
    data: { buyerId: buyer.id, tokenHash, expiresAt },
  });

  return {
    accessToken,
    refreshToken: refreshRaw,
    expiresIn: BUYER_ACCESS_TTL_SEC,
    buyer: {
      id: buyer.id,
      name: buyer.name,
      email: buyer.email,
      phone: buyer.phone,
      mfaEnabled: !!buyer.mfaEnabled,
      dataLane,
    },
  };
}

/** Remove accounts whose 30-day window has ended and that have no open order. */
export async function purgeDueBuyerDeletions(): Promise<number> {
  const due = await prisma.buyer.findMany({
    where: {
      OR: [
        { deletionEffectiveAt: { lte: new Date() }, isActive: true },
        { isActive: false, name: 'Deleted' },
      ],
    },
    select: { id: true },
    take: 50,
  });
  let n = 0;
  for (const row of due) {
    const openOrders = await prisma.order.count({
      where: {
        buyerId: row.id,
        status: { notIn: ['DELIVERED', 'CANCELLED', 'RETURNED', 'FAILED'] },
      },
    });
    if (openOrders > 0) continue;
    const wallet = await prisma.$queryRawUnsafe<{ n: number }[]>(
      `SELECT count(*)::int AS n FROM buyer_wallet_ledger_entries WHERE "buyerId" = $1`,
      row.id
    );
    if (Number(wallet[0]?.n || 0) === 0) {
      await prisma.buyer.delete({ where: { id: row.id } });
      n += 1;
      continue;
    }
    await prisma.buyerRefreshToken.deleteMany({ where: { buyerId: row.id } });
    await prisma.buyerDeviceToken.deleteMany({ where: { buyerId: row.id } });
    await prisma.buyer.update({
      where: { id: row.id },
      data: {
        isActive: false,
        passwordHash: null,
        mfaSecret: null,
        mfaEnabled: false,
        avatarUrl: null,
        email: null,
        phone: null,
        googleSub: null,
        name: 'Deleted',
        deletionRequestedAt: null,
      },
    });
    n += 1;
  }
  if (n) console.log(`[buyer-delete] finalized ${n}`);
  return n;
}
