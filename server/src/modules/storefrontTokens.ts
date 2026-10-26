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

export async function issueBuyerTokens(buyer: {
  id: string;
  email?: string | null;
  phone?: string | null;
  name: string;
  mfaEnabled?: boolean;
  dataLane?: string | null;
}) {
  const dataLane = parseDataLane(buyer.dataLane);
  const accessToken = jwt.sign(
    {
      typ: 'buyer',
      buyerId: buyer.id,
      role: 'BUYER',
      dataLane,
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
