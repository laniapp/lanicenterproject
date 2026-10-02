/**
 * DEPRECATED for live shops — generates placeholder images + nonsense variant
 * titles (e.g. "Hair brush — Outdoor"). Do not run against production catalog.
 *
 * Prefer admin "add from URL" with a real AliExpress/DHgate product link.
 *
 * Usage (dev only):
 *   cd server && HIDE_OLD=1 TARGET=100 npx tsx scripts/seed-fee-only-catalog.ts
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const TARGET = Math.max(100, Math.min(20000, Number(process.env.TARGET) || 10000));
const HIDE_OLD = String(process.env.HIDE_OLD || '1') !== '0';
const USD_IQD = Number(process.env.BAZAAR_USD_IQD_RATE) || 1475;
const MARKUP = 1.35;

type Site = {
  store: string;
  brand: string;
  searchUrl: (q: string) => string;
};

type BaseItem = {
  slug: string;
  en: string;
  ckb: string;
  ar: string;
  category: string;
  usd: number;
  /** Halal-friendly / useful everyday goods only */
  query: string;
};

const SITES: Site[] = [
  {
    store: 'ALIEXPRESS',
    brand: 'AliExpress',
    searchUrl: (q) =>
      `https://www.aliexpress.com/w/wholesale-${encodeURIComponent(q.replace(/\s+/g, '-'))}.html?SortType=total_tranpro_desc`
  },
  {
    store: 'DHGATE',
    brand: 'DHgate',
    searchUrl: (q) =>
      `https://www.dhgate.com/wholesale/search.do?searchkey=${encodeURIComponent(q)}&sort=2`
  },
  {
    store: 'ALIBABA',
    brand: 'Alibaba',
    searchUrl: (q) =>
      `https://www.alibaba.com/trade/search?fsb=y&IndexArea=product_en&SearchText=${encodeURIComponent(q)}`
  },
  {
    store: 'PRINTFUL',
    brand: 'Printful',
    searchUrl: (q) =>
      `https://www.printful.com/custom-products?q=${encodeURIComponent(q)}`
  },
  {
    store: 'CJ',
    brand: 'CJ Dropshipping',
    searchUrl: (q) =>
      `https://cjdropshipping.com/search.html?keyword=${encodeURIComponent(q)}`
  }
];

const VARIANTS = [
  { en: 'Black', ckb: 'ڕەش', ar: 'أسود' },
  { en: 'White', ckb: 'سپی', ar: 'أبيض' },
  { en: 'Blue', ckb: 'شین', ar: 'أزرق' },
  { en: 'Green', ckb: 'سەوز', ar: 'أخضر' },
  { en: 'Gray', ckb: 'خۆڵەمێشی', ar: 'رمادي' },
  { en: 'Pack of 2', ckb: 'کۆمەڵەی ٢', ar: 'عبوة من 2' },
  { en: 'Pack of 5', ckb: 'کۆمەڵەی ٥', ar: 'عبوة من 5' },
  { en: 'Standard', ckb: 'ستاندارد', ar: 'قياسي' },
  { en: 'Pro', ckb: 'پڕۆ', ar: 'احترافي' },
  { en: 'Mini', ckb: 'بچووک', ar: 'صغير' },
  { en: 'Large', ckb: 'گەورە', ar: 'كبير' },
  { en: 'USB-C', ckb: 'USB-C', ar: 'USB-C' },
  { en: 'Wireless', ckb: 'بێتەل', ar: 'لاسلكي' },
  { en: 'Waterproof', ckb: 'ئاوگر', ar: 'مقاوم للماء' },
  { en: 'Travel size', ckb: 'قەبارەی گەشت', ar: 'حجم السفر' },
  { en: 'Family pack', ckb: 'خێزانی', ar: 'عائلي' },
  { en: 'Kids', ckb: 'منداڵان', ar: 'أطفال' },
  { en: 'Office', ckb: 'ئۆفیس', ar: 'مكتب' },
  { en: 'Home', ckb: 'ماڵ', ar: 'منزل' },
  { en: 'Outdoor', ckb: 'دەرەوە', ar: 'خارجي' }
];

/** Useful, everyday, halal-friendly (no alcohol / pork / gambling). */
const BASES: BaseItem[] = [
  { slug: 'phone-case', en: 'Phone case', ckb: 'قاب مۆبایل', ar: 'غطاء هاتف', category: 'Electronics', usd: 3.5, query: 'phone case' },
  { slug: 'screen-protector', en: 'Tempered glass screen protector', ckb: 'پارێزەری شاشە', ar: 'واقي شاشة', category: 'Electronics', usd: 2.2, query: 'tempered glass screen protector' },
  { slug: 'earbuds', en: 'Wireless earbuds', ckb: 'هێدفۆنی بێتەل', ar: 'سماعات لاسلكية', category: 'Electronics', usd: 12, query: 'wireless earbuds' },
  { slug: 'power-bank', en: 'Power bank 10000mAh', ckb: 'پاوەر بانک', ar: 'باور بانك', category: 'Electronics', usd: 9, query: 'power bank 10000mah' },
  { slug: 'usb-cable', en: 'USB-C charging cable', ckb: 'کێبلی شارژ', ar: 'كابل شحن', category: 'Electronics', usd: 2, query: 'usb c cable' },
  { slug: 'wall-charger', en: 'Fast wall charger', ckb: 'شارژەری دیوار', ar: 'شاحن جداري', category: 'Electronics', usd: 5, query: 'fast wall charger' },
  { slug: 'bluetooth-speaker', en: 'Portable Bluetooth speaker', ckb: 'سپیکەری بلوتووس', ar: 'سماعة بلوتوث', category: 'Electronics', usd: 14, query: 'bluetooth speaker' },
  { slug: 'led-desk-lamp', en: 'LED desk lamp', ckb: 'چراغی مێز', ar: 'مصباح مكتب LED', category: 'Home', usd: 8, query: 'led desk lamp' },
  { slug: 'led-strip', en: 'LED strip lights', ckb: 'لایتی ستریپ', ar: 'شريط إضاءة LED', category: 'Home', usd: 6, query: 'led strip lights' },
  { slug: 'storage-box', en: 'Plastic storage organizer', ckb: 'سندوقی کۆگا', ar: 'صندوق تخزين', category: 'Home', usd: 7, query: 'storage organizer box' },
  { slug: 'vacuum-bags', en: 'Vacuum storage bags', ckb: 'جانتای ڤاکیووم', ar: 'أكياس تفريغ هواء', category: 'Home', usd: 5, query: 'vacuum storage bags' },
  { slug: 'kitchen-knife-set', en: 'Kitchen knife set', ckb: 'کۆمەڵە چەقۆ', ar: 'طقم سكاكين مطبخ', category: 'Kitchen', usd: 11, query: 'kitchen knife set' },
  { slug: 'cutting-board', en: 'Cutting board', ckb: 'تەختەی بڕین', ar: 'لوح تقطيع', category: 'Kitchen', usd: 4, query: 'cutting board' },
  { slug: 'food-containers', en: 'Food storage containers', ckb: 'دەفرى خواردن', ar: 'حافظات طعام', category: 'Kitchen', usd: 6, query: 'food storage containers' },
  { slug: 'water-bottle', en: 'Stainless steel water bottle', ckb: 'بوتڵی ئاو', ar: 'زجاجة ماء', category: 'Sports', usd: 7, query: 'stainless steel water bottle' },
  { slug: 'yoga-mat', en: 'Yoga / exercise mat', ckb: 'فەڕشی وەرزش', ar: 'سجادة يوغا', category: 'Sports', usd: 10, query: 'yoga mat' },
  { slug: 'resistance-bands', en: 'Resistance bands set', ckb: 'باندی وەرزش', ar: 'أشرطة مقاومة', category: 'Sports', usd: 6, query: 'resistance bands' },
  { slug: 'jump-rope', en: 'Jump rope', ckb: 'گوری بازدان', ar: 'حبل قفز', category: 'Sports', usd: 3, query: 'jump rope' },
  { slug: 'backpack', en: 'Laptop backpack', ckb: 'جانتای پشت', ar: 'حقيبة ظهر', category: 'Bags', usd: 15, query: 'laptop backpack' },
  { slug: 'travel-organizer', en: 'Travel packing cubes', ckb: 'کۆمەڵەی گەشت', ar: 'منظمات سفر', category: 'Bags', usd: 8, query: 'packing cubes' },
  { slug: 'wallet', en: 'RFID wallet', ckb: 'جزدان', ar: 'محفظة', category: 'Fashion', usd: 6, query: 'rfid wallet' },
  { slug: 'sunglasses', en: 'UV sunglasses', ckb: 'چاوەکانی خۆر', ar: 'نظارة شمس', category: 'Fashion', usd: 5, query: 'uv sunglasses' },
  { slug: 'watch-band', en: 'Smartwatch band', ckb: 'بەندی کاتژمێر', ar: 'سوار ساعة', category: 'Fashion', usd: 3, query: 'smartwatch band' },
  { slug: 'hijab-pins', en: 'Hijab magnet pins set', ckb: 'سنجاقی حیجاب', ar: 'دبابيس حجاب مغناطيس', category: 'Fashion', usd: 2.5, query: 'hijab magnet pins' },
  { slug: 'prayer-mat', en: 'Travel prayer mat', ckb: 'فەڕشی نوێژ', ar: 'سجادة صلاة للسفر', category: 'Faith', usd: 9, query: 'travel prayer mat' },
  { slug: 'miswak-holder', en: 'Miswak travel case', ckb: 'قاپی مسواک', ar: 'حافظة مسواك', category: 'Faith', usd: 2, query: 'miswak case' },
  { slug: 'quran-stand', en: 'Book / Quran stand', ckb: 'ستاندی کتێب', ar: 'حامل مصحف', category: 'Faith', usd: 8, query: 'quran book stand' },
  { slug: 'tasbih', en: 'Tasbih prayer beads', ckb: 'تەسبیح', ar: 'سبحة', category: 'Faith', usd: 3, query: 'tasbih prayer beads' },
  { slug: 'notebook', en: 'A5 notebook pack', ckb: 'دەفتەر', ar: 'دفتر ملاحظات', category: 'Office', usd: 4, query: 'a5 notebook' },
  { slug: 'pen-set', en: 'Gel pen set', ckb: 'کۆمەڵە قەڵەم', ar: 'طقم أقلام', category: 'Office', usd: 3, query: 'gel pen set' },
  { slug: 'desk-organizer', en: 'Desk organizer', ckb: 'ڕێکخەری مێز', ar: 'منظم مكتب', category: 'Office', usd: 7, query: 'desk organizer' },
  { slug: 'mouse-pad', en: 'Large mouse pad', ckb: 'ماوس پاد', ar: 'سجادة ماوس', category: 'Office', usd: 4, query: 'large mouse pad' },
  { slug: 'webcam-cover', en: 'Webcam privacy cover', ckb: 'داپۆشی کامێرا', ar: 'غطاء كاميرا', category: 'Office', usd: 1.5, query: 'webcam cover' },
  { slug: 'hdmi-cable', en: 'HDMI cable', ckb: 'کێبلی HDMI', ar: 'كابل HDMI', category: 'Electronics', usd: 3, query: 'hdmi cable' },
  { slug: 'sd-card', en: 'MicroSD memory card', ckb: 'کارتی بیرگە', ar: 'بطاقة ذاكرة', category: 'Electronics', usd: 8, query: 'microsd card' },
  { slug: 'car-phone-mount', en: 'Car phone holder', ckb: 'هەڵگری مۆبایل بۆ ئۆتۆمبێل', ar: 'حامل جوال للسيارة', category: 'Auto', usd: 5, query: 'car phone holder' },
  { slug: 'car-charger', en: 'Dual USB car charger', ckb: 'شارژەری ئۆتۆمبێل', ar: 'شاحن سيارة', category: 'Auto', usd: 4, query: 'car usb charger' },
  { slug: 'dash-organizer', en: 'Car seat gap organizer', ckb: 'ڕێکخەری ئۆتۆمبێل', ar: 'منظم مقعد السيارة', category: 'Auto', usd: 6, query: 'car seat gap organizer' },
  { slug: 'umbrella', en: 'Compact umbrella', ckb: 'چەتر', ar: 'مظلة', category: 'Travel', usd: 6, query: 'compact umbrella' },
  { slug: 'luggage-tag', en: 'Luggage tags set', ckb: 'تاگی جانتای گەشت', ar: 'علامات أمتعة', category: 'Travel', usd: 2, query: 'luggage tags' },
  { slug: 'neck-pillow', en: 'Travel neck pillow', ckb: 'بالشی مل', ar: 'وسادة رقبة للسفر', category: 'Travel', usd: 7, query: 'travel neck pillow' },
  { slug: 'first-aid', en: 'Mini first aid kit', ckb: 'سندوقی یارمەتی یەکەم', ar: 'حقيبة إسعافات أولية', category: 'Health', usd: 8, query: 'mini first aid kit' },
  { slug: 'thermometer', en: 'Digital thermometer', ckb: 'پلە پێو', ar: 'ميزان حرارة رقمي', category: 'Health', usd: 5, query: 'digital thermometer' },
  { slug: 'nail-clipper', en: 'Nail clipper set', ckb: 'قەیسەری نینۆک', ar: 'طقم قصافة أظافر', category: 'Health', usd: 3, query: 'nail clipper set' },
  { slug: 'toothbrush-holder', en: 'Toothbrush holder', ckb: 'هەڵگری فەرچەی ددان', ar: 'حامل فرشاة أسنان', category: 'Bath', usd: 4, query: 'toothbrush holder' },
  { slug: 'shower-caddy', en: 'Shower caddy', ckb: 'سەبەتەی حەمام', ar: 'رف دش', category: 'Bath', usd: 9, query: 'shower caddy' },
  { slug: 'bath-mat', en: 'Non-slip bath mat', ckb: 'فەڕشی حەمام', ar: 'سجادة حمام', category: 'Bath', usd: 6, query: 'bath mat non slip' },
  { slug: 'plant-pots', en: 'Indoor plant pots set', ckb: 'گوڵدان', ar: 'أصص نباتات', category: 'Garden', usd: 8, query: 'indoor plant pots' },
  { slug: 'garden-gloves', en: 'Garden gloves', ckb: 'دەستکێشی باخ', ar: 'قفازات حديقة', category: 'Garden', usd: 3, query: 'garden gloves' },
  { slug: 'tool-kit', en: 'Home screwdriver tool kit', ckb: 'ئامرازی ماڵ', ar: 'طقم أدوات منزلية', category: 'Tools', usd: 12, query: 'screwdriver tool kit' },
  { slug: 'tape-measure', en: 'Tape measure', ckb: 'مەتر', ar: 'شريط قياس', category: 'Tools', usd: 2.5, query: 'tape measure' },
  { slug: 'flashlight', en: 'Rechargeable flashlight', ckb: 'فانووسی شارژ', ar: 'مصباح يدوي', category: 'Tools', usd: 7, query: 'rechargeable flashlight' },
  { slug: 'extension-cord', en: 'Power strip extension', ckb: 'درێژکەری کارەبا', ar: 'مشترك كهرباء', category: 'Home', usd: 9, query: 'power strip' },
  { slug: 'door-stop', en: 'Door stop wedge', ckb: 'وەستێنەری دەرگا', ar: 'مصد باب', category: 'Home', usd: 2, query: 'door stop' },
  { slug: 'command-hooks', en: 'Adhesive wall hooks', ckb: 'قلاپەی دیوار', ar: 'خطاطيف لاصقة', category: 'Home', usd: 3, query: 'adhesive wall hooks' },
  { slug: 'cable-clips', en: 'Cable management clips', ckb: 'کلیپی کێبل', ar: 'مشابك كابلات', category: 'Office', usd: 2, query: 'cable clips organizer' },
  { slug: 'laptop-stand', en: 'Laptop stand', ckb: 'ستاندی لاپتۆپ', ar: 'حامل لابتوب', category: 'Office', usd: 11, query: 'laptop stand' },
  { slug: 'phone-tripod', en: 'Phone tripod', ckb: 'سێ پایەی مۆبایل', ar: 'حامل ثلاثي للجوال', category: 'Electronics', usd: 8, query: 'phone tripod' },
  { slug: 'ring-light', en: 'LED ring light', ckb: 'ڕینگ لایتی LED', ar: 'إضاءة رينج', category: 'Electronics', usd: 10, query: 'led ring light' },
  { slug: 'sewing-kit', en: 'Travel sewing kit', ckb: 'کۆمەڵەی دروون', ar: 'طقم خياطة', category: 'Home', usd: 3, query: 'travel sewing kit' },
  { slug: 'lint-roller', en: 'Lint roller pack', ckb: 'لینت ڕۆڵەر', ar: 'رول إزالة الوبر', category: 'Home', usd: 3, query: 'lint roller' },
  { slug: 'microfiber-cloth', en: 'Microfiber cleaning cloths', ckb: 'کڵاشی پاککردنەوە', ar: 'مناديل ميكروفايبر', category: 'Home', usd: 4, query: 'microfiber cleaning cloths' },
  { slug: 'laundry-basket', en: 'Collapsible laundry basket', ckb: 'سەبەتەی جلشۆر', ar: 'سلة غسيل', category: 'Home', usd: 8, query: 'collapsible laundry basket' },
  { slug: 'hangers', en: 'Velvet clothes hangers', ckb: 'هەڵگری جل', ar: 'شماعات ملابس', category: 'Home', usd: 7, query: 'velvet hangers' },
  { slug: 'socks-pack', en: 'Cotton socks pack', ckb: 'گۆرەوی', ar: 'جوارب قطنية', category: 'Fashion', usd: 5, query: 'cotton socks pack' },
  { slug: 'beanie', en: 'Winter beanie hat', ckb: 'کڵاوی زستان', ar: 'قبعة شتوية', category: 'Fashion', usd: 4, query: 'winter beanie' },
  { slug: 'gloves', en: 'Touchscreen gloves', ckb: 'دەستکێش', ar: 'قفازات', category: 'Fashion', usd: 5, query: 'touchscreen gloves' },
  { slug: 'scarf', en: 'Soft scarf', ckb: 'سەرپۆش', ar: 'وشاح', category: 'Fashion', usd: 6, query: 'soft scarf' },
  { slug: 'kids-backpack', en: 'Kids school backpack', ckb: 'جانتای قوتابی', ar: 'حقيبة مدرسية', category: 'Kids', usd: 12, query: 'kids school backpack' },
  { slug: 'pencil-case', en: 'Pencil case', ckb: 'قاپی قەڵەم', ar: 'مقلمة', category: 'Kids', usd: 3, query: 'pencil case' },
  { slug: 'building-blocks', en: 'Building blocks set', ckb: 'یاری بلۆک', ar: 'مكعبات بناء', category: 'Kids', usd: 10, query: 'building blocks kids' },
  { slug: 'drawing-set', en: 'Kids drawing set', ckb: 'کۆمەڵەی وێنەکێشان', ar: 'طقم رسم أطفال', category: 'Kids', usd: 6, query: 'kids drawing set' },
  { slug: 'pet-bowl', en: 'Pet food bowl', ckb: 'دەفرى ئاژەڵ', ar: 'وعاء حيوان أليف', category: 'Pets', usd: 4, query: 'pet food bowl' },
  { slug: 'pet-brush', en: 'Pet grooming brush', ckb: 'فەرچەی ئاژەڵ', ar: 'فرشاة حيوان أليف', category: 'Pets', usd: 5, query: 'pet grooming brush' },
  { slug: 'bike-light', en: 'Bike LED light set', ckb: 'لایتی پاسکیل', ar: 'إضاءة دراجة', category: 'Sports', usd: 6, query: 'bike led light' },
  { slug: 'water-filter-bottle', en: 'Filtered water bottle', ckb: 'بوتڵی فلتەر', ar: 'زجاجة بفلتر', category: 'Sports', usd: 11, query: 'filtered water bottle' },
  { slug: 'ice-pack', en: 'Reusable ice pack', ckb: 'سەهۆڵی دووبارە', ar: 'كمادة ثلج', category: 'Health', usd: 4, query: 'reusable ice pack' },
  { slug: 'eye-mask', en: 'Sleep eye mask', ckb: 'ماسکی خەو', ar: 'قناع نوم', category: 'Health', usd: 3, query: 'sleep eye mask' },
  { slug: 'ear-plugs', en: 'Foam ear plugs pack', ckb: 'گۆزەری گوێ', ar: 'سدادات أذن', category: 'Health', usd: 2, query: 'foam ear plugs' },
  { slug: 'humidifier', en: 'Mini USB humidifier', ckb: 'شێدارکەر', ar: 'مرطب هواء صغير', category: 'Home', usd: 9, query: 'usb humidifier' },
  { slug: 'air-purifier-filter', en: 'Air purifier filter replacement', ckb: 'فلتەری هەوا', ar: 'فلتر منقي هواء', category: 'Home', usd: 12, query: 'air purifier filter' },
  { slug: 'clock', en: 'Digital alarm clock', ckb: 'زەنگوڵەی کاتژمێر', ar: 'ساعة منبه', category: 'Home', usd: 8, query: 'digital alarm clock' },
  { slug: 'mirror', en: 'Makeup vanity mirror LED', ckb: 'ئاوێنەی LED', ar: 'مرآة بإضاءة', category: 'Bath', usd: 10, query: 'led vanity mirror' },
  { slug: 'hair-brush', en: 'Hair brush', ckb: 'فەرچەی قژ', ar: 'فرشاة شعر', category: 'Bath', usd: 3, query: 'hair brush' },
  { slug: 'towel-set', en: 'Microfiber towel set', ckb: 'تەوێڵ', ar: 'طقم مناشف', category: 'Bath', usd: 9, query: 'microfiber towel set' },
  { slug: 'spice-jars', en: 'Spice jars set', ckb: 'شوشەی بەهارات', ar: 'طقم برطمانات بهارات', category: 'Kitchen', usd: 7, query: 'spice jars set' },
  { slug: 'silicone-spatula', en: 'Silicone spatula set', ckb: 'کەوچکی سیلیکۆن', ar: 'طقم سيليكون مطبخ', category: 'Kitchen', usd: 5, query: 'silicone spatula set' },
  { slug: 'egg-whisk', en: 'Egg whisk', ckb: 'تێکەڵکەری هێلکە', ar: 'خفاقة بيض', category: 'Kitchen', usd: 2, query: 'egg whisk' },
  { slug: 'lunch-box', en: 'Bento lunch box', ckb: 'سندوقی نانی نیوەڕۆ', ar: 'علبة طعام', category: 'Kitchen', usd: 8, query: 'bento lunch box' },
  { slug: 'tea-infuser', en: 'Tea infuser', ckb: 'فلتەری چا', ar: 'منقعة شاي', category: 'Kitchen', usd: 2.5, query: 'tea infuser' },
  { slug: 'coffee-mug', en: 'Insulated travel mug', ckb: 'گڵاسی گەشت', ar: 'كوب سفر', category: 'Kitchen', usd: 9, query: 'insulated travel mug' },
  { slug: 'keychain', en: 'Keychain multitool', ckb: 'کلیل زنجیر', ar: 'ميدالية أدوات', category: 'Tools', usd: 3, query: 'keychain multitool' },
  { slug: 'padlock', en: 'Combination padlock', ckb: 'قوفڵ', ar: 'قفل رقمي', category: 'Tools', usd: 4, query: 'combination padlock' },
  { slug: 'bike-lock', en: 'Bike cable lock', ckb: 'قوفڵی پاسکیل', ar: 'قفل دراجة', category: 'Sports', usd: 7, query: 'bike cable lock' },
  { slug: 'camping-lantern', en: 'Camping LED lantern', ckb: 'فانووسی کەمپ', ar: 'فانوس تخييم', category: 'Outdoor', usd: 9, query: 'camping led lantern' },
  { slug: 'sleeping-bag-liner', en: 'Sleeping bag liner', ckb: 'ناوەوەی کیسەی خەو', ar: 'بطانة كيس نوم', category: 'Outdoor', usd: 8, query: 'sleeping bag liner' },
  { slug: 'tactical-bag', en: 'Crossbody sling bag', ckb: 'جانتای شان', ar: 'حقيبة كتف', category: 'Bags', usd: 10, query: 'sling bag' },
  { slug: 'card-holder', en: 'Minimalist card holder', ckb: 'هەڵگری کارت', ar: 'حافظة بطاقات', category: 'Fashion', usd: 4, query: 'card holder wallet' },
  { slug: 'belt', en: 'Casual belt', ckb: 'قایش', ar: 'حزام', category: 'Fashion', usd: 6, query: 'casual belt' },
  { slug: 'shoe-insoles', en: 'Comfort shoe insoles', ckb: 'ناوەوەی پێڵاو', ar: 'نعل أحذية', category: 'Fashion', usd: 5, query: 'shoe insoles' },
  { slug: 'shoe-brush', en: 'Shoe cleaning brush', ckb: 'فەرچەی پێڵاو', ar: 'فرشاة أحذية', category: 'Home', usd: 2, query: 'shoe cleaning brush' },
  { slug: 'whiteboard-markers', en: 'Whiteboard markers set', ckb: 'مارکەری تابلۆ', ar: 'أقلام سبورة', category: 'Office', usd: 4, query: 'whiteboard markers' },
  { slug: 'sticky-notes', en: 'Sticky notes pack', ckb: 'نۆتی لکاو', ar: 'ملاحظات لاصقة', category: 'Office', usd: 2, query: 'sticky notes' },
  { slug: 'stapler', en: 'Desktop stapler', ckb: 'هەڵواسەر', ar: 'دباسة', category: 'Office', usd: 3, query: 'desktop stapler' },
  { slug: 'scissors', en: 'Office scissors', ckb: 'مەقەس', ar: 'مقص', category: 'Office', usd: 2.5, query: 'office scissors' },
  { slug: 'calculator', en: 'Desktop calculator', ckb: 'ژمێرەر', ar: 'آلة حاسبة', category: 'Office', usd: 5, query: 'desktop calculator' },
  { slug: 'label-maker-tape', en: 'Label maker tape', ckb: 'تەیپی ناو', ar: 'شريط ملصقات', category: 'Office', usd: 4, query: 'label maker tape' },
  { slug: 'ethernet-cable', en: 'Cat6 ethernet cable', ckb: 'کێبلی ئینتەرنێت', ar: 'كابل شبكة', category: 'Electronics', usd: 4, query: 'cat6 ethernet cable' },
  { slug: 'wifi-antenna', en: 'USB WiFi adapter', ckb: 'وایفای ئەداپتەر', ar: 'محول واي فاي USB', category: 'Electronics', usd: 8, query: 'usb wifi adapter' },
  { slug: 'phone-gimbal', en: 'Phone stabilizer gimbal', ckb: 'جیمباڵی مۆبایل', ar: ' مثبت جوال', category: 'Electronics', usd: 22, query: 'phone gimbal stabilizer' },
  { slug: 'action-mount', en: 'Action camera mount', ckb: 'هەڵگری کامێرا', ar: 'حامل كاميرا أكشن', category: 'Electronics', usd: 6, query: 'action camera mount' },
  { slug: 'tablet-stand', en: 'Tablet stand', ckb: 'ستاندی تابلێت', ar: 'حامل تابلت', category: 'Electronics', usd: 7, query: 'tablet stand' },
  { slug: 'keyboard-cover', en: 'Laptop keyboard cover', ckb: 'داپۆشی کیبۆرد', ar: 'غطاء لوحة مفاتيح', category: 'Electronics', usd: 4, query: 'laptop keyboard cover' },
  { slug: 'cooling-pad', en: 'Laptop cooling pad', ckb: 'ساردکەری لاپتۆپ', ar: 'قاعدة تبريد لابتوب', category: 'Electronics', usd: 12, query: 'laptop cooling pad' },
  { slug: 'smart-plug', en: 'WiFi smart plug', ckb: 'پلاگی زیرایار', ar: 'فيشة ذكية', category: 'Home', usd: 8, query: 'wifi smart plug' },
  { slug: 'door-alarm', en: 'Door window alarm', ckb: 'زەنگی دەرگا', ar: 'إنذار باب', category: 'Home', usd: 5, query: 'door window alarm' },
  { slug: 'night-light', en: 'Motion night light', ckb: 'لایتی شەو', ar: 'إضاءة ليلية', category: 'Home', usd: 6, query: 'motion sensor night light' }
];

function packSummary(en: string, ckb: string, ar: string): string {
  return JSON.stringify({ en, ckb, ar });
}

function priceIqd(usd: number, vi: number): number {
  const bump = 1 + (vi % 5) * 0.04;
  return Math.max(1000, Math.round(usd * bump * USD_IQD * MARKUP));
}

async function resolveSellerId(): Promise<string> {
  const existing = await prisma.seller.findFirst({
    where: { name: 'Lani Dropship' },
    select: { id: true }
  });
  if (existing) return existing.id;
  const created = await prisma.seller.create({
    data: {
      name: 'Lani Dropship',
      businessType: 'JWMLA_SELLER',
      phone: '07000000000',
      isActive: true
    } as any
  });
  return created.id;
}

async function main() {
  console.log(`Seeding up to ${TARGET} fee-only dropship products…`);
  const sellerId = await resolveSellerId();
  console.log('seller', sellerId);

  if (HIDE_OLD) {
    const hid = await prisma.product.updateMany({
      where: {
        OR: [
          { fulfillmentMode: { not: 'DROPSHIP' } },
          {
            AND: [
              { fulfillmentMode: 'DROPSHIP' },
              { sourceStore: { in: ['AMAZON', 'EBAY'] } }
            ]
          }
        ]
      },
      data: { isAvailable: false }
    });
    console.log('hid old/non-fee products', hid.count);
  }

  // Build catalog matrix until TARGET
  type Row = {
    base: BaseItem;
    site: Site;
    variant: (typeof VARIANTS)[number];
    vi: number;
    bi: number;
    si: number;
  };
  const rows: Row[] = [];
  outer: for (let bi = 0; bi < BASES.length; bi++) {
    for (let si = 0; si < SITES.length; si++) {
      for (let vi = 0; vi < VARIANTS.length; vi++) {
        rows.push({
          base: BASES[bi]!,
          site: SITES[si]!,
          variant: VARIANTS[vi]!,
          vi,
          bi,
          si
        });
        if (rows.length >= TARGET) break outer;
      }
    }
  }

  // If still short, cycle again with suffix index
  let extra = 0;
  while (rows.length < TARGET) {
    const bi = extra % BASES.length;
    const si = Math.floor(extra / BASES.length) % SITES.length;
    const vi = Math.floor(extra / (BASES.length * SITES.length)) % VARIANTS.length;
    rows.push({
      base: BASES[bi]!,
      site: SITES[si]!,
      variant: VARIANTS[vi]!,
      vi: vi + 100 + extra,
      bi,
      si
    });
    extra++;
  }

  console.log('planned rows', rows.length);

  const batchSize = 50;
  let created = 0;
  const stamp = Date.now().toString(36).toUpperCase();

  for (let i = 0; i < rows.length; i += batchSize) {
    const chunk = rows.slice(i, i + batchSize);
    await prisma.$transaction(
      async (tx) => {
        for (let j = 0; j < chunk.length; j++) {
          const idx = i + j;
          const { base, site, variant, vi } = chunk[j]!;
          const nameEn = `${base.en} — ${variant.en}`;
          const nameCkb = `${base.ckb} — ${variant.ckb}`;
          const nameAr = `${base.ar} — ${variant.ar}`;
          const retail = priceIqd(base.usd, vi);
          const cost = Math.round(base.usd * USD_IQD);
          const q = `${base.query} ${variant.en}`.trim();
          const url = site.searchUrl(q);
          const sku = `FEE-${site.store.slice(0, 3)}-${stamp}-${idx}`;
          const summaryEn = `Fee-only source (${site.brand}). Useful everyday item. Admin buys on order — no monthly marketplace fee.`;
          const summaryCkb = `سەرچاوەی تەنها کرێ (${site.brand}). کاڵای ڕۆژانەی سوودبەخش. کڕین لەسەر داواکاری.`;
          const summaryAr = `مصدر برسوم فقط (${site.brand}). منتج يومي مفيد. الشراء عند الطلب بدون اشتراك شهري.`;

          const product = await tx.product.create({
            data: {
              nameEn,
              nameCkb,
              nameAr,
              category: base.category,
              brand: site.brand,
              summary: packSummary(summaryEn, summaryCkb, summaryAr),
              productModel: `${base.slug},${base.query},${variant.en}`.slice(0, 200),
              salePrice: retail,
              listPrice: Math.round(retail * 1.15),
              priceTiers: [{ moq: 1, price: retail }],
              isAvailable: true,
              sellerId,
              image: `https://placehold.co/600x600/png?text=${encodeURIComponent(base.slug)}`,
              fulfillmentMode: 'DROPSHIP',
              sourceStore: site.store,
              sourceUrl: url,
              sourceExternalId: `${base.slug}-${site.store}-${idx}`,
              sourceCurrency: 'USD',
              sourceCostIqd: cost,
              dropshipStatus: 'READY',
              soldCount: Math.max(0, 50 - (idx % 50)),
              condition: 'NEW',
              searchDocument: [nameEn, nameCkb, nameAr, base.query, site.brand, base.category]
                .join(' ')
                .slice(0, 2000)
            }
          });
          await tx.productVariant.create({
            data: {
              productId: product.id,
              sku,
              attributes: { Variant: variant.en },
              retailPrice: retail,
              wholesalePrice: retail,
              dividerPrice: retail,
              stock: 99999,
              stockReserved: 0,
              isAvailable: true
            }
          });
          created++;
        }
      },
      { timeout: 120000 }
    );
    if (created % 500 === 0 || created === rows.length) {
      console.log(`created ${created}/${rows.length}`);
    }
  }

  const totalDrop = await prisma.product.count({
    where: { fulfillmentMode: 'DROPSHIP', isAvailable: true }
  });
  const byStore = await prisma.product.groupBy({
    by: ['sourceStore'],
    where: { fulfillmentMode: 'DROPSHIP', isAvailable: true },
    _count: true
  });
  console.log('done', { created, totalDrop, byStore });
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
