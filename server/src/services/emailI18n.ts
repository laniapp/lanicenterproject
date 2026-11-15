/** Transactional email copy — EN / CKB / AR (Lani Center). */

export type EmailLocale = 'en' | 'ckb' | 'ar';

export const EMAIL_LOCALES: EmailLocale[] = ['en', 'ckb', 'ar'];

export function normalizeEmailLocale(raw?: string | null): EmailLocale {
  const v = String(raw || '').trim().toLowerCase();
  if (v === 'ckb' || v === 'ku' || v === 'kurdish') return 'ckb';
  if (v === 'ar' || v === 'arabic') return 'ar';
  return 'en';
}

type OtpCopy = {
  subject: string;
  eyebrow: string;
  greeting: (name: string) => string;
  body: string;
  expires: (n: string) => string;
  ignore: string;
  help: string;
};

type ContactCopy = {
  subject: string;
  eyebrow: string;
  greeting: (name: string) => string;
  body: string;
  thanks: string;
  help: string;
};

export const otpCopy: Record<EmailLocale, OtpCopy> = {
  en: {
    subject: 'verification code',
    eyebrow: 'Security verification',
    greeting: (n) => `Hi ${n},`,
    body: 'Use this one-time code to finish signing in. Do not share it with anyone.',
    expires: (n) => `Expires in ${n} minutes`,
    ignore: 'If you did not request this code, you can ignore this email.',
    help: 'Need help?',
  },
  ckb: {
    subject: 'کۆدی پشتڕاستکردنەوە',
    eyebrow: 'پشتڕاستکردنەوەی ئاسایش',
    greeting: (n) => `سڵاو ${n}،`,
    body: 'ئەم کۆدە بۆ تەواوکردنی چوونەژوورەوەیە. لەگەڵ کەس ھاوبەشی مەکە.',
    expires: (n) => `بەسەردەچێت لە ماوەی ${n} خولەک`,
    ignore: 'ئەگەر تۆ داوای ئەم کۆدەت نەکردووە، ئەم ئیمەیڵە پشتگوێ بخە.',
    help: 'پێویستت بە یارمەتی ھەیە؟',
  },
  ar: {
    subject: 'رمز التحقق',
    eyebrow: 'التحقق الأمني',
    greeting: (n) => `مرحباً ${n}،`,
    body: 'استخدم هذا الرمز لمرة واحدة لإكمال تسجيل الدخول. لا تشاركه مع أحد.',
    expires: (n) => `ينتهي خلال ${n} دقائق`,
    ignore: 'إذا لم تطلب هذا الرمز، يمكنك تجاهل هذه الرسالة.',
    help: 'تحتاج مساعدة؟',
  },
};

export const contactCopy: Record<EmailLocale, ContactCopy> = {
  en: {
    subject: 'We received your message',
    eyebrow: 'Customer support',
    greeting: (n) => `Hi ${n},`,
    body: 'Thanks for writing to Lani Center. Our team will get back to you as soon as possible.',
    thanks: 'We usually reply within one business day.',
    help: 'You can also reach us at',
  },
  ckb: {
    subject: 'پەیامەکەتمان وەرگرت',
    eyebrow: 'پشتگیری کڕیار',
    greeting: (n) => `سڵاو ${n}،`,
    body: 'سوپاس بۆ پەیوەندیکردن بە Lani Center. تیمەکەمان لە زووترین کاتدا وەڵامت دەداتەوە.',
    thanks: 'زۆرجار لە ماوەی یەک ڕۆژی کاردا وەڵام دەدەینەوە.',
    help: 'ھەروەھا دەتوانیت پەیوەندی بکەیت لە',
  },
  ar: {
    subject: 'لقد استلمنا رسالتك',
    eyebrow: 'دعم العملاء',
    greeting: (n) => `مرحباً ${n}،`,
    body: 'شكراً لتواصلك مع Lani Center. سيرد فريقنا عليك في أقرب وقت ممكن.',
    thanks: 'نرد عادةً خلال يوم عمل واحد.',
    help: 'يمكنك أيضاً التواصل عبر',
  },
};

export function isRtlLocale(locale: EmailLocale) {
  return locale === 'ckb' || locale === 'ar';
}
