/**
 * Per-buyer daily AI chat quotas.
 * Free logged-in: AI_CHAT_FREE_DAILY (default 8)
 * Market Plus: AI_CHAT_PLUS_DAILY (default 80)
 * Guest: AI_CHAT_GUEST_DAILY (default 0)
 */
import crypto from 'crypto';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import { aiAllowance } from './membershipPlan.js';
import { buyerMembershipTier } from './promotions.js';
import { baghdadDay } from './dailyAbuseService.js';

const ACTION = 'ai_chat';
const KEY_TYPE = 'buyer';

function envInt(name: string, fallback: number): number {
  const raw = String((ENV as any)[name] ?? process.env[name] ?? fallback).trim();
  const n = Number(raw);
  return Number.isFinite(n) && n >= 0 ? Math.floor(n) : fallback;
}

export function aiChatGuestDaily(): number {
  return envInt('AI_CHAT_GUEST_DAILY', 0);
}

export function aiChatFreeDaily(): number {
  return envInt('AI_CHAT_FREE_DAILY', 8);
}

export function aiChatPlusDaily(): number {
  return envInt('AI_CHAT_PLUS_DAILY', 80);
}

export function aiChatProDaily(): number {
  return envInt('AI_CHAT_PRO_DAILY', 200);
}

function hashBuyer(buyerId: string): string {
  return crypto.createHash('sha256').update(`buyer:${buyerId}`).digest('hex').slice(0, 40);
}

async function readCount(day: string, keyHash: string): Promise<number> {
  const row = await (prisma as any).dailyAbuseCounter.findUnique({
    where: {
      day_action_keyType_keyHash: {
        day,
        action: ACTION,
        keyType: KEY_TYPE,
        keyHash
      }
    }
  });
  return Number(row?.count) || 0;
}

async function bumpCount(day: string, keyHash: string): Promise<number> {
  const row = await (prisma as any).dailyAbuseCounter.upsert({
    where: {
      day_action_keyType_keyHash: {
        day,
        action: ACTION,
        keyType: KEY_TYPE,
        keyHash
      }
    },
    create: {
      day,
      action: ACTION,
      keyType: KEY_TYPE,
      keyHash,
      count: 1
    },
    update: { count: { increment: 1 } }
  });
  return Number(row.count) || 1;
}

export type AiChatQuotaSnapshot = {
  plusActive: boolean;
  limit: number;
  used: number;
  remaining: number;
  day: string;
};

export async function getAiChatQuota(
  buyerId: string | null | undefined
): Promise<AiChatQuotaSnapshot> {
  const day = baghdadDay();
  if (!buyerId) {
    const limit = aiChatGuestDaily();
    return { plusActive: false, limit, used: 0, remaining: limit, day };
  }
  const tier = await buyerMembershipTier(buyerId);
  const allowance = aiAllowance(tier);
  const plusActive = allowance !== 'free';
  const limit =
    allowance === 'pro' ? aiChatProDaily() : allowance === 'plus' ? aiChatPlusDaily() : aiChatFreeDaily();
  const used = await readCount(day, hashBuyer(buyerId));
  const remaining = Math.max(0, limit - used);
  return { plusActive, limit, used, remaining, day };
}

/**
 * Reserve one AI chat turn. Throws status 401/429 with errorKey.
 */
export async function consumeAiChatQuota(buyerId: string | null | undefined): Promise<AiChatQuotaSnapshot> {
  if (!buyerId) {
    throw Object.assign(new Error('Login required for AI assistant'), {
      status: 401,
      errorKey: 'err_ai_login'
    });
  }
  const day = baghdadDay();
  const tier = await buyerMembershipTier(buyerId);
  const allowance = aiAllowance(tier);
  const plusActive = allowance !== 'free';
  const limit =
    allowance === 'pro' ? aiChatProDaily() : allowance === 'plus' ? aiChatPlusDaily() : aiChatFreeDaily();
  if (limit <= 0) {
    throw Object.assign(new Error('AI chat quota exceeded'), {
      status: 429,
      errorKey: plusActive ? 'err_ai_quota' : 'err_ai_plus_required'
    });
  }
  const keyHash = hashBuyer(buyerId);
  const usedBefore = await readCount(day, keyHash);
  if (usedBefore >= limit) {
    throw Object.assign(new Error('AI chat daily limit reached'), {
      status: 429,
      errorKey: plusActive ? 'err_ai_quota' : 'err_ai_plus_required',
      plusActive,
      limit,
      remaining: 0
    });
  }
  const used = await bumpCount(day, keyHash);
  return {
    plusActive,
    limit,
    used,
    remaining: Math.max(0, limit - used),
    day
  };
}
