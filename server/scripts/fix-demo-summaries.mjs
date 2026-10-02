/**
 * Fix trilang product summaries without calling Gemini (quota-safe).
 * Usage: node scripts/fix-demo-summaries.mjs
 */
import 'dotenv/config';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const FIX = {
  'DEMO-SOFA-01': {
    en: 'Comfortable modern velvet 3-seater sofa in green. Soft seating for living rooms.',
    ckb: 'سۆفای مەخمەلی مۆدێرنی ٣ کەسی بە ڕەنگی سەوز. دانیشتنی نەرم بۆ ژووری دانیشتن.',
    ar: 'أريكة مخملية حديثة لثلاثة أشخاص باللون الأخضر. جلوس مريح لغرف المعيشة.',
  },
  'DEMO-CHAIR-02': {
    en: 'Solid oak dining chair with a soft seat. Durable and elegant for everyday meals.',
    ckb: 'کورسیی خواردن لە داری بەهێز بە کورسیی نەرم. بەهێز و جوان بۆ خواردنی ڕۆژانە.',
    ar: 'كرسي طعام من خشب البلوط الصلب بمقعد ناعم. متين وأنيق للوجبات اليومية.',
  },
  'DEMO-LAMP-03': {
    en: 'Warm brass floor lamp for reading corners. Soft light and a tall elegant stand.',
    ckb: 'چرای زەمینی لە برۆنز بۆ گۆشەی خوێندن. ڕووناکی نەرم و ستاندێکی بەرز و جوان.',
    ar: 'مصباح أرضي نحاسي دافئ لزوايا القراءة. ضوء ناعم وقاعدة طويلة أنيقة.',
  },
  'DEMO-TABLE-04': {
    en: 'Marble-top coffee table with metal legs. A clean centerpiece for living rooms.',
    ckb: 'مێزی قاوە بە سەری مەڕمەڕ و قاچی کانزا. ناوەندێکی پاک بۆ ژووری دانیشتن.',
    ar: 'طاولة قهوة بسطح رخامي وأرجل معدنية. قطعة أنيقة لوسط غرفة المعيشة.',
  },
  'DEMO-BED-05': {
    en: 'Soft upholstered king bed frame in beige. Calm comfort for modern bedrooms.',
    ckb: 'چوارچێوەی تەختی کینگ بە قوماشی نەرم و ڕەنگی بێج. ئاسوودەیی بۆ ژووری خەوتنی مۆدێرن.',
    ar: 'إطار سرير كينغ منجد بقماش ناعم بلون بيج. راحة هادئة لغرف النوم العصرية.',
  },
  'DEMO-SHELF-06': {
    en: 'Tall walnut bookshelf with five shelves. Organize books and decor with style.',
    ckb: 'کتێبخانەی بەرزی داری گوێز بە پێنج ڕەف. کتێب و ڕازاندنەوە بە شێوازێکی جوان ڕێکبخە.',
    ar: 'رف كتب طويل من خشب الجوز بخمسة أرفف. رتب كتبك وديكورك بأناقة.',
  },
  'DEMO-MIRROR-07': {
    en: 'Minimal round wall mirror with a thin black frame. Opens up any room.',
    ckb: 'ئاوێنەی دیواری خڕی سادە بە چوارچێوەیەکی باریک و ڕەش. ژوورەکە گەورەتر دەردەخات.',
    ar: 'مرآة جدارية دائرية بسيطة بإطار أسود رفيع. تمنح الغرفة إحساساً بالاتساع.',
  },
  'DEMO-RUG-08': {
    en: 'Soft Persian-style red area rug (200×300). Adds warmth and pattern to living rooms.',
    ckb: 'فەرشی نەرمی شێوازی ئێرانی بە ڕەنگی سوور (٢٠٠×٣٠٠). گەرمی و نەخش بۆ ژووری دانیشتن.',
    ar: 'سجادة ناعمة بنمط فارسي أحمر (٢٠٠×٣٠٠). تضيف دفئاً ونقوشاً لغرف المعيشة.',
  },
  'DEMO-DESK-09': {
    en: 'Clean work desk with a cable tray. Ideal for home office and study rooms.',
    ckb: 'مێزی کاری سادە بە جێگەی وایەر. گونجاو بۆ ئۆفیسی ماڵەوە و ژووری خوێندن.',
    ar: 'مكتب عمل بسيط مع منظم للكابلات. مثالي للعمل من المنزل وغرف الدراسة.',
  },
  'DEMO-CABINET-10': {
    en: 'Oak sideboard with soft-close doors. Storage for dining rooms and living spaces.',
    ckb: 'کابینێتی لای لە دار بەڕوو بە دەرگای هێواشداخراو. کۆگا بۆ ژووری نانخواردن و دانیشتن.',
    ar: 'خزانة جانبية من خشب البلوط بأبواب إغلاق هادئ. تخزين لغرف الطعام والمعيشة.',
  },
  'LC-0002': {
    en: 'Classic prayer beads for everyday use. Smooth finish and comfortable grip.',
    ckb: 'تەسبێحی کلاسیک بۆ بەکارهێنانی ڕۆژانە. ڕوکاری نەرم و گرتنێکی ئاسوودە.',
    ar: 'مسبحة كلاسيكية للاستخدام اليومي. لمسة ناعمة ومقبض مريح.',
  },
};

async function main() {
  let n = 0;
  for (const [sku, s] of Object.entries(FIX)) {
    const summary = JSON.stringify(s);
    const r = await prisma.product.updateMany({ where: { sku }, data: { summary } });
    if (r.count) {
      n += 1;
      console.log('✓', sku);
    }
  }
  console.log(`Fixed ${n} product summaries.`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
