/**
 * Add 200 realistic marketplace products (images + 10s 1080p60 silent HEVC videos)
 * for search QA. Does NOT wipe existing catalog.
 *
 *   npx tsx scripts/seed-200-search-catalog.ts
 */
import 'dotenv/config';
import { randomBytes } from 'crypto';
import { spawn } from 'child_process';
import fs from 'fs/promises';
import path from 'path';
import sharp from 'sharp';
import { PrismaClient } from '@prisma/client';
import { saveOptimizedUpload, UPLOADS_ROOT, PUBLIC_ROOT, sanitizeSellerId, toPublicPath } from '../src/utils/imageStore.js';
import { refreshProductSearchFields, invalidateSearchIndex } from '../src/services/searchIndex.js';

const prisma = new PrismaClient();
const COUNT = 200;
const CONCURRENCY = 1;

type Template = {
  leafHint: string;
  en: string;
  ckb: string;
  ar: string;
  brand: string;
  type: string;
  colors: string[];
  sizes: string[];
  aliases: string[];
  bg: string;
};

/** Real shopper-facing items spanning furniture + fashion + phones + tasbih, etc. */
const TEMPLATES: Template[] = [
  { leafHint: 'Sofas & Living', en: 'Velvet 3-Seater Sofa', ckb: 'سۆفای مۆخملی سێ کورسی', ar: 'كنبة مخملية ثلاثية', brand: 'HomeNest', type: 'Velvet', colors: ['Green', 'Navy', 'Beige'], sizes: ['3-seater'], aliases: ['sofa', 'couch', 'سۆفا', 'كنبة'], bg: '#6B4F3A' },
  { leafHint: 'Sofas & Living', en: 'L-Shape Sectional Sofa', ckb: 'سۆفای گۆشەیی', ar: 'كنبة زاوية', brand: 'ComfortLine', type: 'Fabric', colors: ['Grey', 'Beige'], sizes: ['L-shape'], aliases: ['sectional', 'sofa'], bg: '#5C6B7A' },
  { leafHint: 'Sofas & Living', en: 'Accent Armchair', ckb: 'کورسیی دەستی', ar: 'كرسي بذراعين', brand: 'Atelier', type: 'Fabric', colors: ['Mustard', 'Teal'], sizes: ['Standard'], aliases: ['chair', 'armchair', 'کرسی'], bg: '#7A6B8A' },
  { leafHint: 'Dining & Kitchen', en: 'Oak Dining Table 180cm', ckb: 'مێزی خواردنی دار 180سم', ar: 'طاولة طعام بلوط 180سم', brand: 'OakCraft', type: 'Wood', colors: ['Oak', 'Walnut'], sizes: ['180cm'], aliases: ['table', 'dining', 'مێز', 'طاولة'], bg: '#8B6B4A' },
  { leafHint: 'Dining & Kitchen', en: 'Wood Dining Chair Set', ckb: 'کۆمەڵە کورسیی خواردن', ar: 'طقم كراسي طعام', brand: 'OakCraft', type: 'Wood', colors: ['Natural', 'Black'], sizes: ['Set of 4'], aliases: ['chair', 'dining'], bg: '#8B6B4A' },
  { leafHint: 'Floor & Table Lamps', en: 'Brass Floor Lamp', ckb: 'چرای زەمینی زێڕین', ar: 'مصباح أرضي نحاسي', brand: 'Lumen', type: 'Metal', colors: ['Brass', 'Black'], sizes: ['160cm'], aliases: ['lamp', 'light', 'چراغ', 'مصباح'], bg: '#C9A227' },
  { leafHint: 'Ceiling Lights', en: 'Glass Pendant Light', ckb: 'چرای هەڵواسراو', ar: 'إضاءة معلقة زجاجية', brand: 'Lumen', type: 'Glass', colors: ['Clear', 'Smoke'], sizes: ['40cm'], aliases: ['pendant', 'lamp'], bg: '#C9A227' },
  { leafHint: 'Bedroom', en: 'Upholstered King Bed', ckb: 'جێگای خەوتنی کینگ', ar: 'سرير كينغ منجد', brand: 'SleepWell', type: 'Fabric', colors: ['Beige', 'Grey'], sizes: ['King'], aliases: ['bed', 'جێگا', 'سرير'], bg: '#7A6B8A' },
  { leafHint: 'Bedroom', en: 'Oak Nightstand', ckb: 'مێزی تەنیشت جێگا', ar: 'طاولة سرير بلوط', brand: 'SleepWell', type: 'Wood', colors: ['Oak', 'White'], sizes: ['50x40'], aliases: ['nightstand', 'bedside'], bg: '#7A6B8A' },
  { leafHint: 'Storage', en: 'Walnut Bookshelf', ckb: 'ڕەفی کتێب گوێز', ar: 'رف كتب جوز', brand: 'ShelfCo', type: 'Wood', colors: ['Walnut', 'Black'], sizes: ['200x90'], aliases: ['bookshelf', 'shelf', 'ڕەف'], bg: '#4A5D4E' },
  { leafHint: 'Storage', en: 'White Shoe Cabinet', ckb: 'کابینێتی پێڵاو', ar: 'خزانة أحذية بيضاء', brand: 'ShelfCo', type: 'Wood', colors: ['White'], sizes: ['80x30'], aliases: ['shoe', 'cabinet', 'storage'], bg: '#4A5D4E' },
  { leafHint: 'Rugs & Carpets', en: 'Persian Style Area Rug', ckb: 'فەرشی ڕۆژهەڵاتی', ar: 'سجادة شرقية', brand: 'CarpetHouse', type: 'Textile', colors: ['Red', 'Ivory'], sizes: ['200x300'], aliases: ['rug', 'carpet', 'فەرش', 'سجادة'], bg: '#A65D4E' },
  { leafHint: 'Wall Art & Mirrors', en: 'Round Gold Wall Mirror', ckb: 'ئاوێنەی دیوار زێڕین', ar: 'مرآة جدارية ذهبية', brand: 'Reflect', type: 'Glass', colors: ['Gold'], sizes: ['80cm'], aliases: ['mirror', 'ئاوێنە', 'مرآة'], bg: '#A65D4E' },
  { leafHint: 'Office Furniture', en: 'White Work Desk 140cm', ckb: 'مێزی کاری سپی', ar: 'مكتب عمل أبيض', brand: 'DeskPro', type: 'Wood', colors: ['White', 'Oak'], sizes: ['140x70'], aliases: ['desk', 'office', 'مێزی کار'], bg: '#3D5A6C' },
  { leafHint: 'Office Furniture', en: 'Mesh Office Chair', ckb: 'کورسیی ئۆفیس تۆڕ', ar: 'كرسي مكتب شبكي', brand: 'DeskPro', type: 'Mesh', colors: ['Black'], sizes: ['Standard'], aliases: ['office chair', 'chair'], bg: '#3D5A6C' },
  { leafHint: 'tasbih', en: 'Brown Wooden Tasbih 99 Beads', ckb: 'تەزبیحی دار قاوەیی ٩٩ دانە', ar: 'سبحة خشبية بنية ٩٩ حبة', brand: 'Nur', type: 'Wood', colors: ['Brown'], sizes: ['99'], aliases: ['tasbih', 'تەزبیح', 'تسبیح', 'سبحة', 'prayer beads', 'beads', 'yadyxwa', 'یادی خوا'], bg: '#8B5E3C' },
  { leafHint: 'tasbih', en: 'Black Amber Tasbih 33 Beads', ckb: 'تەزبیحی که‌هروبای ڕەش ٣٣', ar: 'سبحة كهرمان أسود ٣٣', brand: 'Nur', type: 'Amber', colors: ['Black'], sizes: ['33'], aliases: ['tasbih', 'تەزبیح', 'سبحة', 'yadyxwa'], bg: '#2A2A2A' },
  { leafHint: 'tasbih', en: 'Green Jade Prayer Beads', ckb: 'تەزبیحی یەشم سەوز', ar: 'سبحة يشم أخضر', brand: 'Nur', type: 'Stone', colors: ['Green'], sizes: ['99'], aliases: ['tasbih', 'jade', 'prayer', 'یادی خوا'], bg: '#2F6B4F' },
  { leafHint: 'Smartphones', en: 'Galaxy A55 Dual SIM 128GB', ckb: 'گالاکسی A55 دوو سیم ١٢٨گێگ', ar: 'جالاكسي A55 ثنائي الشريحة 128GB', brand: 'Samsung', type: 'Phone', colors: ['Black', 'Lilac'], sizes: ['128GB'], aliases: ['phone', 'smartphone', 'موبایل', 'هاتف', 'samsung'], bg: '#1B3A5F' },
  { leafHint: 'Smartphones', en: 'Redmi Note 13 Pro 256GB', ckb: 'رێدمی نۆت ١٣ پرۆ ٢٥٦گێگ', ar: 'ريدمي نوت ١٣ برو 256GB', brand: 'Xiaomi', type: 'Phone', colors: ['Blue', 'Black'], sizes: ['256GB'], aliases: ['phone', 'redmi', 'موبایل'], bg: '#F24C4C' },
  { leafHint: 'Phone Accessories', en: 'MagSafe Clear Phone Case', ckb: 'کەیسی مۆبایلی ڕوون', ar: 'غطاء هاتف شفاف', brand: 'CaseLab', type: 'Case', colors: ['Clear'], sizes: ['Universal'], aliases: ['phone case', 'case', 'موبایل'], bg: '#4A90A4' },
  { leafHint: 'Phone Accessories', en: '20W USB-C Fast Charger', ckb: 'شارژەری خێرای ٢٠ وات', ar: 'شاحن سريع ٢٠ واط', brand: 'PowerGo', type: 'Charger', colors: ['White'], sizes: ['20W'], aliases: ['charger', 'phone', 'شارژەر'], bg: '#4A90A4' },
  { leafHint: 'Shoes', en: 'Men Leather Formal Shoes', ckb: 'پێڵاوی پیاوانی چەرم', ar: 'حذاء جلدي رجالي', brand: 'Stride', type: 'Leather', colors: ['Black', 'Brown'], sizes: ['42', '43', '44'], aliases: ['shoes', 'پێڵاو', 'حذاء'], bg: '#3E2F2A' },
  { leafHint: 'Shoes', en: 'Women Running Sneakers', ckb: 'پێڵاوی ڕاکردنی ژنان', ar: 'حذاء رياضي نسائي', brand: 'Stride', type: 'Mesh', colors: ['White', 'Pink'], sizes: ['38', '39', '40'], aliases: ['shoes', 'sneakers'], bg: '#E8A0BF' },
  { leafHint: 'Bags', en: 'Leather Crossbody Bag', ckb: 'جانتای شانەی چەرم', ar: 'حقيبة كتف جلدية', brand: 'Carry', type: 'Leather', colors: ['Brown', 'Black'], sizes: ['Medium'], aliases: ['bag', 'جانتا', 'حقيبة'], bg: '#6B4F3A' },
  { leafHint: 'Skincare', en: 'Vitamin C Face Serum 30ml', ckb: 'سیرۆمی ڤیتامین سی ٣٠مل', ar: 'سيروم فيتامين سي ٣٠مل', brand: 'GlowLab', type: 'Serum', colors: ['Orange'], sizes: ['30ml'], aliases: ['serum', 'skincare', 'عناية'], bg: '#F0A05A' },
  { leafHint: 'Makeup', en: 'Matte Lipstick Rose Nude', ckb: 'سووری لێوی مات ڕۆز', ar: 'أحمر شفاه مطفي وردي', brand: 'GlowLab', type: 'Lipstick', colors: ['Rose'], sizes: ['3.5g'], aliases: ['lipstick', 'makeup'], bg: '#C45C7A' },
  { leafHint: 'Haircare', en: 'Argan Hair Oil 100ml', ckb: 'ڕۆنی قژی ئەرگان ١٠٠مل', ar: 'زيت شعر أرجان ١٠٠مل', brand: 'GlowLab', type: 'Oil', colors: ['Gold'], sizes: ['100ml'], aliases: ['hair oil', 'argan'], bg: '#C9A227' },
  { leafHint: 'Personal Care', en: 'Floral Eau de Parfum 50ml', ckb: 'عەتری گوڵ ٥٠مل', ar: 'عطر زهري ٥٠مل', brand: 'Scentura', type: 'Perfume', colors: ['Pink'], sizes: ['50ml'], aliases: ['perfume', 'عطر', 'بۆن'], bg: '#9B59B6' },
  { leafHint: 'Personal Care', en: 'Woody Men Cologne 100ml', ckb: 'کۆلۆنی پیاوانی دار ١٠٠مل', ar: 'كولونيا رجالية خشبية ١٠٠مل', brand: 'Scentura', type: 'Cologne', colors: ['Amber'], sizes: ['100ml'], aliases: ['perfume', 'cologne', 'عطر'], bg: '#5D4037' },
  { leafHint: 'Cookware', en: 'Nonstick Frying Pan 28cm', ckb: 'سەرەکەی نەلکاو ٢٨سم', ar: 'مقلاة غير لاصقة ٢٨سم', brand: 'ChefWare', type: 'Nonstick', colors: ['Black'], sizes: ['28cm'], aliases: ['pan', 'cookware', 'مطبخ'], bg: '#455A64' },
  { leafHint: 'Tableware', en: 'Porcelain Dinner Set 24pcs', ckb: 'سێتی خواردنی چینی ٢٤ پارچە', ar: 'طقم عشاء بورسلين ٢٤ قطعة', brand: 'ChefWare', type: 'Porcelain', colors: ['White'], sizes: ['24pcs'], aliases: ['dinner set', 'tableware'], bg: '#ECEFF1' },
  { leafHint: 'Small Appliances', en: 'Stainless Electric Kettle 1.7L', ckb: 'قوری کارەبایی ١٫٧ لیتر', ar: 'غلاية كهربائية ١٫٧ لتر', brand: 'HomeVolt', type: 'Steel', colors: ['Silver'], sizes: ['1.7L'], aliases: ['kettle', 'appliance'], bg: '#607D8B' },
  { leafHint: 'Televisions', en: '55 Inch 4K Smart TV', ckb: 'تەلەفزیۆنی زیرز ٥٥ ئینج ٤کەی', ar: 'تلفزيون ذكي ٥٥ إنش 4K', brand: 'Vision', type: 'LED', colors: ['Black'], sizes: ['55"'], aliases: ['tv', 'television', 'تەلەفزیۆن'], bg: '#212121' },
  { leafHint: 'Speakers & Headphones', en: 'Wireless Bluetooth Earbuds', ckb: 'گوێچکەی بێتەل', ar: 'سماعات لاسلكية', brand: 'SoundPeak', type: 'Bluetooth', colors: ['White', 'Black'], sizes: ['One size'], aliases: ['earbuds', 'headphones', 'speaker'], bg: '#1565C0' },
  { leafHint: 'Laptops', en: '15.6 Inch i5 Laptop 16GB', ckb: 'لابتۆپی ١٥٫٦ ئینج ١٦گێگ', ar: 'لابتوب ١٥٫٦ إنش ١٦GB', brand: 'TechBook', type: 'Notebook', colors: ['Silver'], sizes: ['16GB'], aliases: ['laptop', 'computer', 'لابتۆپ'], bg: '#37474F' },
  { leafHint: 'Tablets', en: '10.1 Inch Android Tablet 64GB', ckb: 'تابلێتی ١٠٫١ ئینج ٦٤گێگ', ar: 'تابلت ١٠٫١ إنش 64GB', brand: 'TechBook', type: 'Tablet', colors: ['Grey'], sizes: ['64GB'], aliases: ['tablet', 'تابلێت'], bg: '#546E7A' },
  { leafHint: 'Fitness', en: 'Adjustable Dumbbell Pair 20kg', ckb: 'جووتێک دامبێلی ٢٠ کیلۆ', ar: 'زوج دامبل ٢٠ كغ', brand: 'FitCore', type: 'Iron', colors: ['Black'], sizes: ['20kg'], aliases: ['dumbbell', 'fitness', 'gym'], bg: '#263238' },
  { leafHint: 'Camping & Hiking', en: '2-Person Camping Tent', ckb: 'چادرێکی دوو کەسی', ar: 'خيمة لشخصين', brand: 'TrailOut', type: 'Nylon', colors: ['Green'], sizes: ['2-person'], aliases: ['tent', 'camping'], bg: '#2E7D32' },
  { leafHint: 'Car Accessories', en: 'Car Phone Holder Magnetic', ckb: 'هەڵگری مۆبایلی سەیارە', ar: 'حامل هاتف للسيارة', brand: 'AutoKit', type: 'Magnet', colors: ['Black'], sizes: ['Universal'], aliases: ['car', 'phone holder'], bg: '#424242' },
  { leafHint: 'Toys & Games', en: 'Wooden Building Blocks 100pcs', ckb: 'بلۆکی دار ١٠٠ پارچە', ar: 'مكعبات خشبية ١٠٠ قطعة', brand: 'PlayNest', type: 'Wood', colors: ['Multicolor'], sizes: ['100pcs'], aliases: ['toys', 'blocks', 'یاری'], bg: '#FFB300' },
  { leafHint: 'Kids Shoes', en: 'Kids Light-Up Sneakers', ckb: 'پێڵاوی منداڵانی ڕووناک', ar: 'حذاء أطفال مضيء', brand: 'KidStep', type: 'Mesh', colors: ['Blue', 'Pink'], sizes: ['28', '30', '32'], aliases: ['kids shoes', 'sneakers'], bg: '#29B6F6' },
  { leafHint: 'Clothing', en: 'Cotton Men Polo Shirt', ckb: 'جلکێکی پیاوانی کۆتن', ar: 'قميص بولو قطني رجالي', brand: 'WearDay', type: 'Cotton', colors: ['Navy', 'White'], sizes: ['M', 'L', 'XL'], aliases: ['shirt', 'polo', 'clothing'], bg: '#1565C0' },
  { leafHint: "Women's Fashion", en: 'Summer Floral Midi Dress', ckb: 'جلوبەرگی هاوینەی گوڵدار', ar: 'فستان صيفي مزهر', brand: 'WearDay', type: 'Cotton', colors: ['Floral'], sizes: ['S', 'M', 'L'], aliases: ['dress', 'فستان', 'جلوبەرگ'], bg: '#EC407A' },
  { leafHint: 'Mattresses & Pillows', en: 'Memory Foam Pillow Pair', ckb: 'جووتێک بالێفی میمۆری فۆم', ar: 'زوج وسائد ميموري فوم', brand: 'SleepWell', type: 'Foam', colors: ['White'], sizes: ['Standard'], aliases: ['pillow', 'bedding'], bg: '#F5F5F5' },
  { leafHint: 'Bedding Sets', en: 'Cotton Queen Bedding Set', ckb: 'سێتی جێگای کۆتن کوین', ar: 'طقم مفارش كوين قطن', brand: 'SleepWell', type: 'Cotton', colors: ['Ivory', 'Grey'], sizes: ['Queen'], aliases: ['bedding', 'sheets'], bg: '#EFEBE9' },
  { leafHint: 'Vases & Ornaments', en: 'Ceramic Vase Set of 3', ckb: 'کۆمەڵە گۆزەی سێ دانە', ar: 'طقم مزهريات ٣ قطع', brand: 'DecorArt', type: 'Ceramic', colors: ['Terracotta'], sizes: ['Set of 3'], aliases: ['vase', 'decor', 'گۆزە'], bg: '#BF360C' },
  { leafHint: 'Cushions & Throws', en: 'Velvet Throw Pillow Cover', ckb: 'ڕووکەشی بالێفی مۆخمل', ar: 'غطاء وسادة مخملي', brand: 'DecorArt', type: 'Velvet', colors: ['Emerald'], sizes: ['45x45'], aliases: ['cushion', 'pillow'], bg: '#00695C' },
  { leafHint: 'Pantry', en: 'Extra Virgin Olive Oil 1L', ckb: 'زەیتی زەیتوونی ١ لیتر', ar: 'زيت زيتون بكر ١ لتر', brand: 'FarmFresh', type: 'Oil', colors: ['Green'], sizes: ['1L'], aliases: ['olive oil', 'grocery'], bg: '#827717' },
  { leafHint: 'Snacks & Sweets', en: 'Assorted Dates Box 500g', ckb: 'سندوقی خورمای ٥٠٠گم', ar: 'علبة تمر مشكلة ٥٠٠غ', brand: 'FarmFresh', type: 'Dates', colors: ['Brown'], sizes: ['500g'], aliases: ['dates', 'تمر', 'خورما'], bg: '#5D4037' },
];

function packSummary(en: string, ckb: string, ar: string) {
  return JSON.stringify({ en, ckb, ar });
}

function sku() {
  return `SRCH-${randomBytes(4).toString('hex').toUpperCase()}`;
}

function pick<T>(arr: T[], i: number) {
  return arr[i % arr.length];
}

function priceBand(i: number) {
  const retail = 12000 + ((i * 37957) % 890000);
  const wholesale = Math.round(retail * 0.82);
  const divider = Math.round(retail * 0.72);
  return { retail, wholesale, divider };
}

function runFfmpeg(args: string[], timeoutMs = 5 * 60 * 1000): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn('ffmpeg', args, { stdio: ['ignore', 'ignore', 'pipe'] });
    let stderr = '';
    const timer = setTimeout(() => {
      child.kill('SIGKILL');
      reject(new Error('ffmpeg timeout'));
    }, timeoutMs);
    child.stderr.on('data', (c) => {
      stderr += String(c);
    });
    child.on('error', (err) => {
      clearTimeout(timer);
      reject(err);
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code === 0) resolve();
      else reject(new Error(`ffmpeg exit ${code}: ${stderr.slice(-300)}`));
    });
  });
}

function escXml(s: string) {
  return String(s || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

async function makeLocalProductImage(opts: {
  sellerId: string;
  stem: string;
  title: string;
  category: string;
  bg: string;
  variant: number;
}): Promise<{ publicUrl: string; absPath: string }> {
  const { sellerId, stem, title, category, bg, variant } = opts;
  const shade = variant === 0 ? bg : variant === 1 ? '#222222' : '#F4F1EC';
  const fg = variant === 2 ? '#1A1A1A' : '#FFFFFF';
  const safeTitle = escXml(title).slice(0, 40);
  const safeCat = escXml(category).slice(0, 40);
  const svg = `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="1200" viewBox="0 0 1200 1200">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${shade}"/>
      <stop offset="100%" stop-color="${bg}"/>
    </linearGradient>
  </defs>
  <rect width="1200" height="1200" fill="url(#g)"/>
  <rect x="70" y="70" width="1060" height="1060" rx="40" fill="none" stroke="${fg}" stroke-opacity="0.28" stroke-width="4"/>
  <text x="600" y="460" text-anchor="middle" font-family="Arial, sans-serif" font-size="36" fill="${fg}" opacity="0.85">${safeCat}</text>
  <text x="600" y="560" text-anchor="middle" font-family="Arial, sans-serif" font-size="48" font-weight="700" fill="${fg}">${safeTitle}</text>
  <text x="600" y="650" text-anchor="middle" font-family="Arial, sans-serif" font-size="26" fill="${fg}" opacity="0.7">Lani Center · Search QA</text>
</svg>`;
  const buf = await sharp(Buffer.from(svg)).jpeg({ quality: 88, mozjpeg: true }).toBuffer();
  const saved = await saveOptimizedUpload(buf, 'products', stem, sellerId);
  const absPath = path.join(PUBLIC_ROOT, saved.relativePath);
  return { publicUrl: saved.publicUrl, absPath };
}

async function makeProductVideoFromImage(opts: {
  imageAbs: string;
  sellerId: string;
  productId: string;
}): Promise<string> {
  const org = sanitizeSellerId(opts.sellerId);
  const dir = path.join(UPLOADS_ROOT, 'organizations', org, 'videos');
  await fs.mkdir(dir, { recursive: true });
  const filename = `${opts.productId}-${Date.now()}.mp4`;
  const outputAbs = path.join(dir, filename);
  const relativePath = path.posix.join('uploads', 'organizations', org, 'videos', filename);

  // Same target as production pipeline: 1080p60 silent HEVC CRF33 (~0.5–1MB).
  // Seed uses veryfast so 200 clips finish in reasonable time.
  await runFfmpeg([
    '-y',
    '-loop',
    '1',
    '-i',
    opts.imageAbs,
    '-t',
    '10',
    '-vf',
    'scale=1080:1080:force_original_aspect_ratio=decrease,pad=1080:1080:(ow-iw)/2:(oh-ih)/2,fps=60',
    '-c:v',
    'libx265',
    '-crf',
    '33',
    '-preset',
    'ultrafast',
    '-tag:v',
    'hvc1',
    '-pix_fmt',
    'yuv420p',
    '-an',
    '-movflags',
    '+faststart',
    outputAbs
  ]);

  return toPublicPath(relativePath);
}

async function resolveSeller() {
  const fromEnv = String(process.env.STOREFRONT_ORG_ID || '').trim();
  if (fromEnv) {
    const org = await prisma.seller.findFirst({
      where: { id: fromEnv, isActive: true },
      select: { id: true, name: true }
    });
    if (org) return org;
  }
  return (
    (await prisma.seller.findFirst({
      where: {
        isActive: true,
        OR: [
          { name: { equals: 'Lani Center', mode: 'insensitive' } },
          { name: { contains: 'Lani', mode: 'insensitive' } },
          { name: { contains: 'لانی' } },
          // Pre-Lani storefront rows still present on some DBs:
          { name: { contains: 'سانا' } },
        ],
      },
      select: { id: true, name: true }
    })) ||
    (await prisma.seller.findFirst({
      where: { isActive: true },
      select: { id: true, name: true },
      orderBy: { createdAt: 'asc' }
    }))
  );
}

async function loadLeafCategories() {
  const all = await prisma.category.findMany({
    where: { sellerId: null },
    select: { id: true, nameEn: true, nameCkb: true, nameAr: true, parentId: true }
  });
  const parents = new Set(all.map((c) => c.parentId).filter(Boolean) as string[]);
  return all.filter((c) => !parents.has(c.id));
}

function matchLeaf(leaves: Awaited<ReturnType<typeof loadLeafCategories>>, hint: string) {
  const exact = leaves.find((c) => c.nameEn.toLowerCase() === hint.toLowerCase());
  if (exact) return exact;
  return (
    leaves.find((c) => c.nameEn.toLowerCase().includes(hint.toLowerCase().split(' ')[0])) ||
    leaves[0]
  );
}

async function mapPool<T>(items: T[], limit: number, fn: (item: T, i: number) => Promise<void>) {
  let i = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (i < items.length) {
      const idx = i++;
      await fn(items[idx], idx);
    }
  });
  await Promise.all(workers);
}

async function main() {
  const seller = await resolveSeller();
  if (!seller) {
    console.error('No active seller found.');
    process.exit(1);
  }
  const leaves = await loadLeafCategories();
  if (!leaves.length) {
    console.error('No platform leaf categories. Run seed-standard-categories first.');
    process.exit(1);
  }
  console.log(`Seller: ${seller.name} (${seller.id})`);
  console.log(`Leaf categories: ${leaves.length}; seeding ${COUNT} products…`);

  const jobs = Array.from({ length: COUNT }, (_, i) => i);
  const createdIds: string[] = [];

  await mapPool(jobs, CONCURRENCY, async (i) => {
    try {
    const t = TEMPLATES[i % TEMPLATES.length];
    const leaf = matchLeaf(leaves, t.leafHint);
    if (!leaf) {
      console.warn(`  ! no leaf for ${t.leafHint}`);
      return;
    }
    const color = pick(t.colors, i);
    const size = pick(t.sizes, Math.floor(i / 3));
    const edition = Math.floor(i / TEMPLATES.length) + 1;
    const nameEn = `${color} ${t.en}${edition > 1 ? ` #${edition}` : ''}`;
    const nameCkb = `${t.ckb} — ${color}${edition > 1 ? ` #${edition}` : ''}`;
    const nameAr = `${t.ar} ${color}${edition > 1 ? ` #${edition}` : ''}`;
    const summaryEn = `${nameEn}. ${t.type} · ${size}. Real catalog item for search QA (${t.aliases.join(', ')}).`;
    const summaryCkb = `${nameCkb}. جۆر: ${t.type}. قەبارە: ${size}. بەرهەمی ڕاستەقینە بۆ تاقیکردنەوەی گەڕان.`;
    const summaryAr = `${nameAr}. النوع: ${t.type}. المقاس: ${size}. منتج حقيقي لاختبار البحث.`;
    const { retail, wholesale, divider } = priceBand(i);
    const productSku = sku();

    const gallery: string[] = [];
    let primaryAbs = '';
    for (let g = 0; g < 2; g++) {
      const img = await makeLocalProductImage({
        sellerId: seller.id,
        stem: `${productSku}-${g + 1}`,
        title: nameEn,
        category: leaf.nameEn,
        bg: t.bg,
        variant: g
      });
      gallery.push(img.publicUrl);
      if (g === 0) primaryAbs = img.absPath;
    }

    const searchDocument = [
      nameEn,
      nameCkb,
      nameAr,
      leaf.nameEn,
      leaf.nameCkb || '',
      leaf.nameAr || '',
      t.brand,
      color,
      t.type,
      size,
      ...t.aliases
    ]
      .join(' ')
      .toLowerCase();

    const product = await prisma.product.create({
      data: {
        nameEn,
        nameCkb,
        nameAr,
        category: leaf.nameEn,
        categoryId: leaf.id,
        brand: t.brand,
        colors: color,
        productType: t.type,
        productModel: t.aliases.slice(0, 4).join(', '),
        size,
        summary: packSummary(summaryEn, summaryCkb, summaryAr),
        wholesaleMoq: 1 + (i % 5),
        dividerMoq: 10 + (i % 20),
        priceTiers: [
          { moq: 1, price: retail },
          { moq: 5, price: wholesale },
          { moq: 20, price: divider }
        ],
        isAvailable: true,
        image: gallery[0],
        images: gallery,
        searchDocument,
        condition: 'NEW',
        listPrice: Math.round(retail * 1.15),
        salePrice: retail,
        laniChoice: i % 11 === 0,
        sampleAvailable: i % 7 === 0,
        soldCount: (i * 3) % 120,
        inTheBox: 'Product + packaging',
        warrantyText: i % 2 === 0 ? '6 months seller warranty' : '1 year warranty',
        sellerId: seller.id,
        barcode: `89${String(100000000 + i).slice(0, 11)}`,
        variants: {
          create: [
            {
              sku: productSku,
              attributes: { Color: color, Size: size },
              titleEn: nameEn,
              titleCkb: nameCkb,
              titleAr: nameAr,
              retailPrice: retail,
              wholesalePrice: wholesale,
              dividerPrice: divider,
              stock: 15 + (i % 80),
              isAvailable: true
            }
          ]
        }
      }
    });
    createdIds.push(product.id);

    try {
      const videoUrl = await makeProductVideoFromImage({
        imageAbs: primaryAbs,
        sellerId: seller.id,
        productId: product.id
      });
      await prisma.product.update({
        where: { id: product.id },
        data: { videoUrl }
      });
    } catch (err: any) {
      console.warn(`  ! video failed #${i + 1}: ${err?.message || err}`);
    }

    if ((i + 1) % 10 === 0) console.log(`  + ${i + 1}/${COUNT}`);
    } catch (err: any) {
      console.warn(`  ! product #${i + 1} failed: ${err?.message || err}`);
    }
  });

  console.log('Refreshing search index…');
  for (const id of createdIds) {
    try {
      await refreshProductSearchFields(id);
    } catch {
      /* optional */
    }
  }

  invalidateSearchIndex('seed-200');
  const pc = await prisma.product.count({ where: { sellerId: seller.id } });
  console.log(`Done. Seller now has ${pc} products (added ${createdIds.length}).`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
