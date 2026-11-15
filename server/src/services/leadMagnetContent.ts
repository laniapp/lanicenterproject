export type MagnetLocale = 'ar' | 'ckb' | 'en';

export type MagnetCopy = {
  keyword: string;
  title: string;
  subtitle: string;
  tip1: string;
  tipsLocked: string[];
  ctaUnlock: string;
  nextDefault: string;
  appDeepLink: string;
};

export const LEAD_MAGNET_SLUGS = ['wholesale', 'pay', 'seller'] as const;
export type LeadMagnetSlug = (typeof LEAD_MAGNET_SLUGS)[number];

export const LEAD_MAGNET_SET = new Set<string>(LEAD_MAGNET_SLUGS);

const CONTENT: Record<LeadMagnetSlug, Record<MagnetLocale, MagnetCopy>> = {
  wholesale: {
    ar: {
      keyword: 'جملة',
      title: 'دليل السلة متعددة الموردين + الحد الأدنى للطلب',
      subtitle: '٣ أشياء قبل ما تشتري جملة على إنستغرام. افتح الباقي برمز الهاتف.',
      tip1: '١) لا تشترِ من مورد واحد فقط دون مقارنة سعر الوحدة والحد الأدنى (MOQ).',
      tipsLocked: [
        '٢) سلّة Lani Center تقسّم الطلب على عدة موردين. اعرف عدد التوصيلات قبل الدفع.',
        '٣) ثبّت رقمك وعنوانك قبل أول طلب COD لتقليل الرفض والاحتيال.',
      ],
      ctaUnlock: 'أرسل الرمز لفتح الدليل الكامل',
      nextDefault: '/',
      appDeepLink: 'lanicenter://app/',
    },
    ckb: {
      keyword: 'جملة',
      title: 'ڕێنمایی سەبەتەی فرە-دابینکەر + MOQ',
      subtitle: '٣ شت پێش کڕینی جوملە لە ئینستاگرام. باقی بە کۆدی مۆبایل بکەرەوە.',
      tip1: '١) تەنھا لە یەک دابینکەر مەکڕە بەبێ بەراوردکردنی نرخ و MOQ.',
      tipsLocked: [
        '٢) سەبەتەی Lani Center داواکاری دابەش دەکات. پێش پارەدان ژمارەی گەیاندن بزانە.',
        '٣) پێش یەکەم COD ژمارە و ناونیشان پشتڕاست بکە.',
      ],
      ctaUnlock: 'کۆد بنێرە بۆ کردنەوەی ڕێنمایی تەواو',
      nextDefault: '/',
      appDeepLink: 'lanicenter://app/',
    },
    en: {
      keyword: 'wholesale',
      title: 'Multi-supplier cart + MOQ guide',
      subtitle: '3 things before buying wholesale on Instagram. Unlock the rest with a phone code.',
      tip1: '1) Don’t buy from one supplier without comparing unit price and MOQ.',
      tipsLocked: [
        '2) The Lani Center cart splits an order across suppliers. See how many deliveries you will get before you pay.',
        '3) Verify phone + pin your address before your first COD order.',
      ],
      ctaUnlock: 'Send code to unlock the full guide',
      nextDefault: '/',
      appDeepLink: 'lanicenter://app/',
    },
  },
  pay: {
    ar: {
      keyword: 'دفع',
      title: 'مقارنة الدفع: COD مقابل المحافظ',
      subtitle: 'متى تستخدم COD ومتى FIB / FastPay / ZainCash / SuperQi / AsiaPay.',
      tip1: '١) للطلبات الصغيرة جرّب COD؛ للمبالغ الكبيرة فضّل محفظة داخل الموقع.',
      tipsLocked: [
        '٢) ادفع داخل Lani Center من غير تحويل خارجي يقطع السلة، وتأكد من مبلغ الدينار.',
        '٣) إذا فشلت المحفظة: أعد المحاولة أو بدّل الطريقة من نفس الشاشة.',
      ],
      ctaUnlock: 'أرسل الرمز لفتح مقارنة الدفع',
      nextDefault: '/checkout',
      appDeepLink: 'lanicenter://app/checkout',
    },
    ckb: {
      keyword: 'دفع',
      title: 'بەراوردی پارەدان: COD بەرامبەر جزدان',
      subtitle: 'کەی COD و کەی FIB / FastPay / ZainCash / SuperQi / AsiaPay.',
      tip1: '١) بۆ داواکاری بچووک COD؛ بۆ بڕی گەورە جزدان لەناو ماڵپەڕ.',
      tipsLocked: [
        '٢) لەناو Lani Center پارە بدە. بڕی دینار پشتڕاست بکە.',
        '٣) ئەگەر جزدان سەرنەکەوێت: دووبارە ھەوڵ بدە یان شێواز بگۆڕە.',
      ],
      ctaUnlock: 'کۆد بنێرە بۆ کردنەوەی بەراورد',
      nextDefault: '/checkout',
      appDeepLink: 'lanicenter://app/checkout',
    },
    en: {
      keyword: 'pay',
      title: 'COD vs wallet comparison',
      subtitle: 'When to use COD vs FIB / FastPay / ZainCash / SuperQi / AsiaPay.',
      tip1: '1) Small orders: COD is fine. Larger IQD totals: prefer an on-site wallet.',
      tipsLocked: [
        '2) Pay inside Lani (stay-on-site) and confirm the IQD amount before you approve.',
        '3) If a wallet fails, try again or switch method on the same sheet. Do not leave the cart.',
      ],
      ctaUnlock: 'Send code to unlock the payment guide',
      nextDefault: '/checkout',
      appDeepLink: 'lanicenter://app/checkout',
    },
  },
  seller: {
    ar: {
      keyword: 'تاجر',
      title: 'قائمة الإدراج خلال ٢٤ ساعة',
      subtitle: '٣ خطوات لتجهيز متجرك على Lani قبل أول طلب.',
      tip1: '١) جهّز ٣ صور واضحة لكل منتج + سعر بالدينار + سياسة إرجاع.',
      tipsLocked: [
        '٢) فعّل رقم الهاتف ومناطق التوصيل قبل النشر (بوابة الثقة).',
        '٣) شارك رمز QR للمنتج عبر واتساب. المبيعات تبدأ من عندك.',
      ],
      ctaUnlock: 'أرسل الرمز لفتح قائمة التاجر',
      nextDefault: 'https://sellers.lanicenter.com',
      appDeepLink: 'https://sellers.lanicenter.com',
    },
    ckb: {
      keyword: 'تاجر',
      title: 'لیستی دانان لە ٢٤ کاتژمێردا',
      subtitle: '٣ ھەنگاو بۆ ئامادەکردنی فرۆشگا پێش یەکەم داواکاری.',
      tip1: '١) ٣ وێنەی ڕوون + نرخ بە دینار + سیاسەتی گەڕاندنەوە.',
      tipsLocked: [
        '٢) پێش بڵاوکردنەوە ژمارە و ناوچەی گەیاندن چالاک بکە.',
        '٣) QRی بەرھەم لە واتساپ ھاوبەش بکە.',
      ],
      ctaUnlock: 'کۆد بنێرە بۆ کردنەوەی لیست',
      nextDefault: 'https://sellers.lanicenter.com',
      appDeepLink: 'https://sellers.lanicenter.com',
    },
    en: {
      keyword: 'seller',
      title: 'List-in-24h seller checklist',
      subtitle: '3 steps to get your store live on Lani Center before the first order.',
      tip1: '1) Prepare ≥3 clear photos per SKU + IQD price + return policy.',
      tipsLocked: [
        '2) Verify phone + delivery zones before publish (trust gate).',
        '3) Share the product QR on WhatsApp. Your own network is the first channel.',
      ],
      ctaUnlock: 'Send code to unlock the seller checklist',
      nextDefault: 'https://sellers.lanicenter.com',
      appDeepLink: 'https://sellers.lanicenter.com',
    },
  },
};

export function resolveMagnetLocale(raw?: string | null): MagnetLocale {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v.startsWith('en')) return 'en';
  return 'ckb';
}

export function getMagnetContent(slug: string, locale: MagnetLocale): MagnetCopy | null {
  if (!LEAD_MAGNET_SET.has(slug)) return null;
  return CONTENT[slug as LeadMagnetSlug][locale];
}
