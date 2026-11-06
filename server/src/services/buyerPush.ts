import { prisma } from '../db.js';
import {
  ntfyConfigured,
  ntfyTopicForBuyer,
  sendNtfy
} from './ntfyPush.js';
import { isFcmConfigured, sendFcm } from './fcmSend.js';

type PushLang = 'en' | 'ckb' | 'ar';

/** Must match Flutter LocalPushService channel + res/raw/lani_order.ogg */
export const BUYER_ORDER_CHANNEL = 'lani_orders_v2';

const STATUS_COPY: Record<string, Record<PushLang, { title: string; body: string }>> = {
  PENDING: {
    en: { title: '🧾 Order received', body: 'We got your order and will confirm it soon.' },
    ckb: { title: '🧾 داواکاری وەرگیرا', body: 'داواکارییەکەت وەرگیرا؛ بەم زووانە پشتڕاست دەکرێتەوە.' },
    ar: { title: '🧾 تم استلام الطلب', body: 'استلمنا طلبك وسنؤكده قريباً.' }
  },
  AWAITING_PAYMENT: {
    en: { title: '💳 Payment needed', body: 'Complete payment to confirm your order.' },
    ckb: { title: '💳 پارەدان پێویستە', body: 'پارەدان تەواو بکە بۆ پشتڕاستکردنەوەی داواکاری.' },
    ar: { title: '💳 يلزم الدفع', body: 'أكمل الدفع لتأكيد طلبك.' }
  },
  CONFIRMED: {
    en: { title: '✅ Order confirmed', body: 'Your order is confirmed and being prepared.' },
    ckb: { title: '✅ داواکاری پشتڕاستکرا', body: 'داواکارییەکەت پشتڕاستکرا و ئامادە دەکرێت.' },
    ar: { title: '✅ تم تأكيد الطلب', body: 'تم تأكيد طلبك ويجري تجهيزه.' }
  },
  PROCESSING: {
    en: { title: '📦 Preparing your order', body: 'Your order is being prepared.' },
    ckb: { title: '📦 ئامادەکردن', body: 'داواکارییەکەت ئامادە دەکرێت.' },
    ar: { title: '📦 جاري التجهيز', body: 'طلبك قيد التجهيز.' }
  },
  SHIPPED: {
    en: { title: '🚚 Order on the way', body: 'Your order has been shipped.' },
    ckb: { title: '🚚 لە ڕێگادایە', body: 'داواکارییەکەت نێردرا.' },
    ar: { title: '🚚 الطلب في الطريق', body: 'تم شحن طلبك.' }
  },
  DISPATCHED: {
    en: { title: '🛵 Out for delivery', body: 'Your order is out for delivery.' },
    ckb: { title: '🛵 بۆ گەیاندن', body: 'داواکارییەکەت بۆ گەیاندن دەرچوو.' },
    ar: { title: '🛵 خرج للتوصيل', body: 'طلبك خرج للتوصيل.' }
  },
  DELIVERED: {
    en: { title: '✅ Delivered', body: 'Your order was delivered. Enjoy!' },
    ckb: { title: '✅ گەیشت', body: 'داواکارییەکەت گەیشت. سوودمەند بە!' },
    ar: { title: '✅ تم التسليم', body: 'تم تسليم طلبك. بالتوفيق!' }
  },
  RETURNED: {
    en: { title: '↩️ Return received', body: 'Your return request was received.' },
    ckb: { title: '↩️ گەڕاندنەوە', body: 'داواکاری گەڕاندنەوە وەرگیرا.' },
    ar: { title: '↩️ تم الاسترجاع', body: 'تم استلام طلب الإرجاع.' }
  },
  CANCELLED: {
    en: { title: '🚫 Order cancelled', body: 'Your order was cancelled.' },
    ckb: { title: '🚫 هەڵوەشاوە', body: 'داواکارییەکەت هەڵوەشایەوە.' },
    ar: { title: '🚫 أُلغي الطلب', body: 'تم إلغاء طلبك.' }
  },
  FAILED: {
    en: { title: '⚠️ Order failed', body: 'Something went wrong with your order.' },
    ckb: { title: '⚠️ سەرکەوتوو نەبوو', body: 'کێشەیەک لە داواکارییەکەت هەبوو.' },
    ar: { title: '⚠️ فشل الطلب', body: 'حدثت مشكلة في طلبك.' }
  },
  PAID: {
    en: { title: '💳 Payment received', body: 'Payment confirmed. Thank you!' },
    ckb: { title: '💳 پارەدان وەرگیرا', body: 'پارەدان پشتڕاستکرا. سوپاس!' },
    ar: { title: '💳 تم الدفع', body: 'تم تأكيد الدفع. شكراً!' }
  }
};

function normalizeLang(raw?: string | null): PushLang {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v.startsWith('ckb') || v.startsWith('ku')) return 'ckb';
  return 'en';
}

function copyFor(status: string, lang: PushLang): { title: string; body: string } {
  const key = String(status || '').toUpperCase();
  const row = STATUS_COPY[key] || STATUS_COPY.PROCESSING;
  return row[lang] || row.en;
}

export function isBuyerPushConfigured(): boolean {
  return isFcmConfigured() || ntfyConfigured();
}

export async function upsertBuyerDeviceToken(opts: {
  buyerId: string;
  token: string;
  platform?: string;
  lang?: string;
}): Promise<void> {
  const token = String(opts.token || '').trim();
  const platform = String(opts.platform || 'unknown').slice(0, 32);
  if (!token || token.length < 8) return;
  const lang = normalizeLang(opts.lang);
  await (prisma as any).buyerDeviceToken.upsert({
    where: { token },
    create: { buyerId: opts.buyerId, token, platform, lang },
    update: { buyerId: opts.buyerId, platform, lang, updatedAt: new Date() }
  });
}

export async function removeBuyerDeviceToken(buyerId: string, token: string): Promise<void> {
  const t = String(token || '').trim();
  if (!t) return;
  await (prisma as any).buyerDeviceToken.deleteMany({ where: { buyerId, token: t } });
}

/** Notify buyer via FCM (killed-app) + ntfy (foreground SSE). */
export async function notifyBuyerOrderUpdate(opts: {
  buyerId?: string | null;
  orderId: string;
  status: string;
}): Promise<void> {
  const buyerId = String(opts.buyerId || '').trim();
  if (!buyerId || !isBuyerPushConfigured()) return;

  let lang: PushLang = 'ckb';
  try {
    const row = await (prisma as any).buyerDeviceToken.findFirst({
      where: { buyerId },
      orderBy: { updatedAt: 'desc' },
      select: { lang: true }
    });
    lang = normalizeLang(row?.lang || 'ckb');
  } catch {
    /* keep ckb */
  }
  const copy = copyFor(opts.status, lang);
  const data = {
    type: 'order',
    orderId: opts.orderId,
    status: String(opts.status || '').toUpperCase(),
    audience: 'buyer',
    app: 'buyer'
  };

  if (ntfyConfigured()) {
    try {
      await sendNtfy({
        topic: ntfyTopicForBuyer(buyerId),
        title: copy.title,
        body: copy.body,
        data,
        priority: 4
      });
    } catch (err: any) {
      console.warn('[buyerPush] ntfy failed', err?.message || err);
    }
  }

  if (!isFcmConfigured()) return;
  try {
    const tokens = await (prisma as any).buyerDeviceToken.findMany({
      where: { buyerId },
      take: 20
    });
    const stale: string[] = [];
    for (const row of tokens) {
      const rowLang = normalizeLang(row.lang);
      const rowCopy = copyFor(opts.status, rowLang);
      const result = await sendFcm({
        token: row.token,
        title: rowCopy.title,
        body: rowCopy.body,
        data,
        channelId: BUYER_ORDER_CHANNEL,
        sound: 'lani_order'
      });
      if (result === 'gone') stale.push(row.token);
    }
    if (stale.length) {
      await (prisma as any).buyerDeviceToken.deleteMany({
        where: { token: { in: stale } }
      });
    }
  } catch (err: any) {
    console.warn('[buyerPush] FCM notify failed', err?.message || err);
  }
}
