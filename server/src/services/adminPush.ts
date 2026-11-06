/**
 * Platform operator push. Closed-app delivery is FCM.
 * One note per inbound desk event, only to operators on that data lane.
 */
import { randomUUID } from 'crypto';
import type { Request, Response } from 'express';
import { prisma } from '../db.js';
import { isFcmConfigured, sendFcm } from './fcmSend.js';

export const ADMIN_CHANNEL = 'lani_admin_v1';

type Lang = 'en' | 'ckb' | 'ar' | 'bad';

const COPY: Record<string, Record<Lang, { title: string; body: string }>> = {
  order_new: {
    en: { title: '🛒 New order', body: 'A new order arrived.' },
    ckb: { title: '🛒 داواکاری نوێ', body: 'داواکارییەکی نوێ گەیشت.' },
    ar: { title: '🛒 طلب جديد', body: 'وصل طلب جديد.' },
    bad: { title: '🛒 داواکارییا نوێ', body: 'داواکارییەکا نوێ هات.' }
  },
  application: {
    en: { title: '🏪 Seller application', body: 'A new seller asked to open a shop.' },
    ckb: { title: '🏪 داواکاری فرۆشیار', body: 'فرۆشیارێکی نوێ داوای کردنەوەی دووکانی کرد.' },
    ar: { title: '🏪 طلب بائع', body: 'بائع جديد طلب فتح متجر.' },
    bad: { title: '🏪 داخوازییا فرۆشیاری', body: 'فرۆشیارەکێ نوێ داخوازییا دووکانێ کر.' }
  },
  kyc: {
    en: { title: '🪪 Identity review', body: 'A seller sent documents for review.' },
    ckb: { title: '🪪 پێداچوونەوەی ناسنامە', body: 'فرۆشیارێک بەڵگەکانی نارد بۆ پێداچوونەوە.' },
    ar: { title: '🪪 مراجعة الهوية', body: 'أرسل بائع مستنداته للمراجعة.' },
    bad: { title: '🪪 پشکنینا ناسنامێ', body: 'فرۆشیارەکی بەڵگەیێن خۆ ناردین بۆ پشکنینێ.' }
  },
  inquiry: {
    en: { title: '💬 New question', body: 'A shop received a new question.' },
    ckb: { title: '💬 پرسیاری نوێ', body: 'پرسیارێکی نوێ لە فرۆشگا هات.' },
    ar: { title: '💬 سؤال جديد', body: 'وصل سؤال جديد إلى متجر.' },
    bad: { title: '💬 پرسیارەکا نوێ', body: 'پرسیارەکا نوێ ژ فرۆشگەهێ هات.' }
  }
};

function normalizeLang(raw?: string | null): Lang {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v.startsWith('bad') || v.includes('badini')) return 'bad';
  if (v.startsWith('ckb') || v.startsWith('ku')) return 'ckb';
  return 'en';
}

export async function upsertPlatformDeviceToken(opts: {
  platformOperatorId: string;
  token: string;
  platform?: string;
  lang?: string;
}): Promise<void> {
  const token = String(opts.token || '').trim();
  const platform = String(opts.platform || 'unknown').slice(0, 32);
  if (!token || token.length < 20) return;
  const lang = normalizeLang(opts.lang);
  const id = randomUUID();
  await prisma.$executeRaw`
    INSERT INTO platform_operator_device_tokens
      (id, "platformOperatorId", token, platform, lang, "createdAt", "updatedAt")
    VALUES
      (${id}, ${opts.platformOperatorId}, ${token}, ${platform}, ${lang}, NOW(), NOW())
    ON CONFLICT (token) DO UPDATE SET
      "platformOperatorId" = EXCLUDED."platformOperatorId",
      platform = EXCLUDED.platform,
      lang = EXCLUDED.lang,
      "updatedAt" = NOW()
  `;
}

export async function removePlatformDeviceToken(
  platformOperatorId: string,
  token: string
): Promise<void> {
  const t = String(token || '').trim();
  if (!t) return;
  await prisma.$executeRaw`
    DELETE FROM platform_operator_device_tokens
    WHERE "platformOperatorId" = ${platformOperatorId} AND token = ${t}
  `;
}

export async function notifyPlatformOperators(opts: {
  type: string;
  route?: string;
  sellerId?: string | null;
  payload?: Record<string, string>;
}): Promise<void> {
  if (!isFcmConfigured()) return;
  const type = String(opts.type || '').trim();
  const copy = COPY[type];
  if (!copy) return;

  let lane = 'PUBLIC';
  const sellerId = String(opts.sellerId || '').trim();
  if (sellerId) {
    try {
      const seller = await prisma.seller.findUnique({
        where: { id: sellerId },
        select: { dataLane: true }
      });
      if (String(seller?.dataLane || '').toUpperCase() === 'TEST') lane = 'TEST';
    } catch {
      lane = 'PUBLIC';
    }
  }

  const tokens = await prisma.$queryRaw<Array<{ token: string; lang: string }>>`
    SELECT t.token, t.lang
    FROM platform_operator_device_tokens t
    INNER JOIN platform_operators o ON o.id = t."platformOperatorId"
    WHERE o."isActive" = true AND o."dataLane"::text = ${lane}
    LIMIT 80
  `;
  const data: Record<string, string> = {
    type,
    audience: 'admin',
    app: 'admin',
    route: opts.route || '/',
    ...(opts.payload || {})
  };
  const stale: string[] = [];
  for (const row of tokens) {
    const lang = normalizeLang(row.lang);
    const text = copy[lang] || copy.ckb;
    const result = await sendFcm({
      token: row.token,
      title: text.title,
      body: text.body,
      data,
      channelId: ADMIN_CHANNEL,
      sound: 'default'
    });
    if (result === 'gone') stale.push(row.token);
  }
  if (stale.length) {
    for (const token of stale) {
      await prisma.$executeRaw`
        DELETE FROM platform_operator_device_tokens WHERE token = ${token}
      `;
    }
  }
}

export async function registerPlatformPushToken(req: Request, res: Response) {
  try {
    const operator = (req as any).PlatformOperator;
    if (!operator?.id) {
      return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
    }
    const token = String(req.body?.token || '').trim();
    if (token.length < 20) {
      return res.status(400).json({ error: 'Invalid push token', errorKey: 'err_push_token' });
    }
    await upsertPlatformDeviceToken({
      platformOperatorId: operator.id,
      token,
      platform: req.body?.platform,
      lang: req.body?.lang || req.get('accept-language')
    });
    res.json({ status: 'ok' });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to register push token' });
  }
}

export async function unregisterPlatformPushToken(req: Request, res: Response) {
  try {
    const operator = (req as any).PlatformOperator;
    if (!operator?.id) {
      return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });
    }
    await removePlatformDeviceToken(operator.id, String(req.body?.token || ''));
    res.json({ status: 'ok' });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to unregister push token' });
  }
}
