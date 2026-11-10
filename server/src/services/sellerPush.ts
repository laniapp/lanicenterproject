import { prisma } from '../db.js';
import {
  ntfyConfigured,
  ntfyTopicForSellerStaff,
  sendNtfy
} from './ntfyPush.js';
import { isFcmConfigured, sendFcm, type FcmSound } from './fcmSend.js';

type PushLang = 'en' | 'ckb' | 'ar';

/** Must match LiveAlarmService channel + res/raw sound. */
export const SELLER_ALARM_CHANNEL = 'lani_seller_alarm_v2';

function normalizeLang(raw?: string | null): PushLang {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v.startsWith('ckb') || v.startsWith('ku')) return 'ckb';
  return 'en';
}

export function isSellerPushConfigured(): boolean {
  return isFcmConfigured() || ntfyConfigured();
}

function soundForType(type: string): FcmSound {
  const t = String(type || '').toLowerCase();
  if (t.includes('chat')) return 'lani_chat';
  if (t.includes('order_new') || t === 'new_order' || t === 'order_new') return 'lani_order_alarm';
  return 'lani_order_alarm';
}

const COPY: Record<string, Record<PushLang, { title: string; body: string }>> = {
  order_new: {
    en: { title: '🛒 New order', body: 'A new order just arrived.' },
    ckb: { title: '🛒 داواکاری نوێ', body: 'داواکارییەکی نوێ گەیشت.' },
    ar: { title: '🛒 طلب جديد', body: 'وصل طلب جديد للتو.' }
  },
  order_cancel: {
    en: { title: '🚫 Order cancelled', body: 'A buyer cancelled an order.' },
    ckb: { title: '🚫 داواکاری هەڵوەشا', body: 'کڕیار داواکارییەک هەڵوەشاند.' },
    ar: { title: '🚫 طلب ملغى', body: 'ألغى المشتري طلباً.' }
  },
  order_return: {
    en: { title: '↩️ Return requested', body: 'A buyer requested a return.' },
    ckb: { title: '↩️ گەڕاندنەوە', body: 'کڕیار داوای گەڕاندنەوەی کرد.' },
    ar: { title: '↩️ طلب إرجاع', body: 'طلب المشتري إرجاعاً.' }
  },
  order_paid: {
    en: { title: '💳 Order paid', body: 'Payment confirmed for an order.' },
    ckb: { title: '💳 پارەدرا', body: 'پارەدانی داواکاری پشتڕاستکرا.' },
    ar: { title: '💳 تم الدفع', body: 'تم تأكيد دفع الطلب.' }
  },
  order_status: {
    en: { title: '📦 Order updated', body: 'An order status changed.' },
    ckb: { title: '📦 داواکاری نوێکرا', body: 'دۆخی داواکاری گۆڕا.' },
    ar: { title: '📦 تحديث طلب', body: 'تغيرت حالة طلب.' }
  },
  chat: {
    en: { title: '💬 New message', body: 'You have a new order message.' },
    ckb: { title: '💬 نامەی نوێ', body: 'نامەیەکی نوێت لەسەر داواکاری هەیە.' },
    ar: { title: '💬 رسالة جديدة', body: 'لديك رسالة جديدة على الطلب.' }
  },
  low_stock: {
    en: { title: '📉 Low stock', body: 'A product is running low.' },
    ckb: { title: '📉 کەمی کۆگا', body: 'بەرهەمێک کۆگای کەمە.' },
    ar: { title: '📉 مخزون منخفض', body: 'منتج أوشك على النفاد.' }
  },
  not_received: {
    en: { title: '📦 Order not received', body: 'A buyer did not receive this order. Open it and fix the delivery.' },
    ckb: { title: '📦 کاڵاکە نەگەیشت', body: 'کڕیار ئەم داواکارییەی وەرنەگرت. دۆسییەکە بکەرەوە و گەیاندنەکە چاک بکە.' },
    ar: { title: '📦 لم يصل الطلب', body: 'لم يستلم المشتري هذا الطلب. افتحه وأصلح التوصيل.' }
  }
};

export async function upsertSellerDeviceToken(opts: {
  sellerStaffId: string;
  token: string;
  platform?: string;
  lang?: string;
}): Promise<void> {
  const token = String(opts.token || '').trim();
  const platform = String(opts.platform || 'ntfy').slice(0, 32);
  if (!token || token.length < 8) return;
  await (prisma as any).sellerDeviceToken.upsert({
    where: { token },
    create: {
      sellerStaffId: opts.sellerStaffId,
      token,
      platform,
      lang: normalizeLang(opts.lang)
    },
    update: {
      sellerStaffId: opts.sellerStaffId,
      platform,
      lang: normalizeLang(opts.lang),
      updatedAt: new Date()
    }
  });
}

export async function removeSellerDeviceToken(sellerStaffId: string, token: string): Promise<void> {
  const t = String(token || '').trim();
  if (!t) return;
  await (prisma as any).sellerDeviceToken.deleteMany({ where: { sellerStaffId, token: t } });
}

function prefsAllow(prefsRaw: unknown, type: string): boolean {
  if (!prefsRaw) return true;
  try {
    const prefs = typeof prefsRaw === 'string' ? JSON.parse(prefsRaw) : prefsRaw;
    if (!prefs || typeof prefs !== 'object') return true;
    const t = String(type || '');
    let key = t;
    if (t.startsWith('order') || t === 'payment_received' || t === 'order_cancelled' || t === 'order_status') {
      if (Object.prototype.hasOwnProperty.call(prefs, t)) key = t;
      else if (t === 'order_cancelled' && 'order_cancelled' in prefs) key = 'order_cancelled';
      else if (t === 'payment_received' && 'payment_received' in prefs) key = 'payment_received';
      else if ((t === 'order_status' || t.startsWith('order_status')) && 'order_status' in prefs) key = 'order_status';
      else if ((t === 'order_new' || t === 'new_order') && 'new_order' in prefs) key = 'new_order';
      else key = 'orders';
    } else if (t === 'low_stock' || t === 'stock') {
      key = 'stock' in prefs ? 'stock' : 'low_stock' in prefs ? 'low_stock' : 'stock';
    } else if (t.startsWith('chat') || t === 'chat_message') {
      key = 'chat_message' in prefs ? 'chat_message' : 'chat';
    } else if (t === 'review' || t === 'review_received') {
      key = 'review_received' in prefs ? 'review_received' : t;
    }
    if ((prefs as any)[key] === false) return false;
    return true;
  } catch {
    return true;
  }
}

/** Persist inbox row + ntfy + FCM to staff (copy per device lang). */
export async function notifySellerStaff(opts: {
  sellerId: string;
  type: string;
  title?: string;
  body?: string;
  payload?: Record<string, unknown>;
  staffId?: string | null;
}): Promise<void> {
  const sellerId = String(opts.sellerId || '').trim();
  if (!sellerId) return;
  const type = String(opts.type || 'order_new');
  const langDefault: PushLang = 'ckb';
  const fallback = COPY[type]?.[langDefault] || COPY.order_new.ckb;
  // Prefer localized COPY over caller English titles when type is known.
  const hasTypedCopy = Boolean(COPY[type]);
  const title = hasTypedCopy ? fallback.title : opts.title || fallback.title;
  const body = hasTypedCopy ? fallback.body : opts.body || fallback.body;

  try {
    await (prisma as any).sellerNotification.create({
      data: {
        sellerId,
        staffId: opts.staffId || null,
        type,
        title,
        body,
        payload: {
          ...(opts.payload || {}),
          key: `push_${type}`
        }
      }
    });
    try {
      const { publishLive } = await import('./liveBus.js');
      publishLive({
        type: 'notifications',
        sellerId,
        payload: { action: 'create', notifType: type }
      });
    } catch {
      /* ignore */
    }
  } catch (err: any) {
    console.warn('[sellerPush] inbox write failed', err?.message || err);
  }

  if (!isSellerPushConfigured()) return;

  try {
    const staff = await prisma.sellerStaff.findMany({
      where: {
        sellerId,
        isActive: true,
        status: 'ACTIVE',
        ...(opts.staffId ? { id: opts.staffId } : {})
      },
      select: { id: true, notifPrefsJson: true }
    });
    const staffIds = staff.filter((s) => prefsAllow(s.notifPrefsJson, type)).map((s) => s.id);
    if (!staffIds.length) return;

    const data: Record<string, string> = {
      type,
      audience: 'seller',
      app: 'seller',
      ...(opts.payload
        ? Object.fromEntries(Object.entries(opts.payload).map(([k, v]) => [k, String(v ?? '')]))
        : {})
    };

    const tokens = await (prisma as any).sellerDeviceToken.findMany({
      where: { sellerStaffId: { in: staffIds } },
      take: 200
    });

    if (ntfyConfigured()) {
      for (const staffId of staffIds) {
        const row = tokens.find(
          (t: any) =>
            t.sellerStaffId === staffId &&
            (String(t.platform || '').toLowerCase() === 'ntfy' ||
              String(t.token || '').startsWith('lani-s-'))
        );
        const lang = normalizeLang(row?.lang || langDefault);
        const copy = COPY[type]?.[lang] || fallback;
        await sendNtfy({
          topic: ntfyTopicForSellerStaff(staffId),
          title: copy.title,
          body: copy.body,
          data,
          priority: 5
        });
      }
    }

    if (!isFcmConfigured()) return;
    const stale: string[] = [];
    const sound = soundForType(type);
    for (const row of tokens) {
      if (
        String(row.platform || '').toLowerCase() === 'ntfy' ||
        String(row.token || '').startsWith('lani-s-')
      ) {
        continue;
      }
      const lang = normalizeLang(row.lang);
      const copy = COPY[type]?.[lang] || fallback;
      const result = await sendFcm({
        token: row.token,
        title: copy.title,
        body: copy.body,
        data,
        channelId: SELLER_ALARM_CHANNEL,
        sound
      });
      if (result === 'gone') stale.push(row.token);
    }
    if (stale.length) {
      await (prisma as any).sellerDeviceToken.deleteMany({
        where: { token: { in: stale } }
      });
    }
  } catch (err: any) {
    console.warn('[sellerPush] notify failed', err?.message || err);
  }
}
