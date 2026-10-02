#!/usr/bin/env node
/**
 * Apply curated en→ckb/ar title localization for seeded demo dropship products.
 * Does not call Gemini (works offline / without 429). Brand names stay Latin.
 *
 *   APPLY=1 node scripts/localize-demo-titles.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

const COLORS = {
  Black: { ckb: 'ڕەش', ar: 'أسود' },
  White: { ckb: 'سپی', ar: 'أبيض' },
  Red: { ckb: 'سور', ar: 'أحمر' },
  Blue: { ckb: 'شین', ar: 'أزرق' },
  Green: { ckb: 'سەوز', ar: 'أخضر' },
  Pink: { ckb: 'پەمەیی', ar: 'وردي' },
  Gray: { ckb: 'خۆڵەمێشی', ar: 'رمادي' },
  Grey: { ckb: 'خۆڵەمێشی', ar: 'رمادي' },
  Silver: { ckb: 'زیوی', ar: 'فضي' },
  Gold: { ckb: 'زەڕین', ar: 'ذهبي' },
};

/** Longer phrases first. */
const PHRASES = [
  ['Wireless Headphones', { ckb: 'هێدفۆنی بێتەل', ar: 'سماعات رأس لاسلكية' }],
  ['Wireless Earbuds', { ckb: 'گوێچکەی بێتەل', ar: 'سماعات أذن لاسلكية' }],
  ['Wireless Mouse', { ckb: 'ماوسی بێتەل', ar: 'فأرة لاسلكية' }],
  ['Portable Charger', { ckb: 'شارژەری هەڵگر', ar: 'شاحن محمول' }],
  ['Super Fast Charging', { ckb: 'شارژکردنی زۆر خێرا', ar: 'شحن فائق السرعة' }],
  ['USB-C PD Fast Charging', { ckb: 'شارژکردنی خێرای USB-C PD', ar: 'شحن سريع USB-C PD' }],
  ['USB-C Fast Charging', { ckb: 'شارژکردنی خێرای USB-C', ar: 'شحن سريع USB-C' }],
  ['GaN III Fast Charging', { ckb: 'شارژکردنی خێرای GaN III', ar: 'شحن سريع GaN III' }],
  ['Fast Charging', { ckb: 'شارژکردنی خێرا', ar: 'شحن سريع' }],
  ['Foldable Plug', { ckb: 'پڵاگی تاوکراو', ar: 'قابس قابل للطي' }],
  ['BoostCharge', { ckb: 'بووستچارژ', ar: 'بوست تشارج' }],
  ['Power Bank', { ckb: 'پاوەربانک', ar: 'بنك طاقة' }],
  ['Compatible with', { ckb: 'گونجاو لەگەڵ', ar: 'متوافق مع' }],
  ['and More', { ckb: 'و زیاتر', ar: 'والمزيد' }],
  ['MacBook Pro/Air', { ckb: 'ماکبووک پرۆ/ئێر', ar: 'ماك بوك برو/اير' }],
  ['MacBook Pro', { ckb: 'ماکبووک پرۆ', ar: 'ماك بوك برو' }],
  ['Nintendo Switch', { ckb: 'نینتێندۆ سویچ', ar: 'نينتندو سويتش' }],
  ['Samsung Galaxy', { ckb: 'سامسۆنگ گالاکسی', ar: 'سامسونج غالاكسي' }],
  ['Smart Speaker', { ckb: 'سپیکەری زیراڵا', ar: 'مكبر صوت ذكي' }],
  ['Air Fryer', { ckb: 'فرێی هەوا', ar: 'قلاية هوائية' }],
  ['Instant Pot', { ckb: 'زۆدکووکەر', ar: 'قدر ضغط' }],
  ['Paperwhite', { ckb: 'پەیپەروایت', ar: 'بيبروايت' }],
  ['Galaxy Buds', { ckb: 'گالاکسی بادز', ar: 'غالاكسي بادز' }],
  ['AirPods Pro', { ckb: 'ئێرپۆدز پرۆ', ar: 'إيربودز برو' }],
  ['AirPods', { ckb: 'ئێرپۆدز', ar: 'إيربودز' }],
  ['AirTag', { ckb: 'ئێرتاگ', ar: 'إيرتاج' }],
  ['Fire HD', { ckb: 'فایر HD', ar: 'فاير إتش دي' }],
  ['Echo Dot', { ckb: 'ئێکۆ دۆت', ar: 'إيكو دوت' }],
  ['Echo Pop', { ckb: 'ئێکۆ پۆپ', ar: 'إيكو بوب' }],
  ['Kindle Scribe', { ckb: 'کیندڵ سکرایب', ar: 'كيندل سكرايب' }],
  ['Kindle', { ckb: 'کیندڵ', ar: 'كيندل' }],
  ['Tablet', { ckb: 'تابلێت', ar: 'جهاز لوحي' }],
  ['Headphones', { ckb: 'هێدفۆن', ar: 'سماعات رأس' }],
  ['Earbuds', { ckb: 'گوێچکە', ar: 'سماعات أذن' }],
  ['Charger', { ckb: 'شارژەر', ar: 'شاحن' }],
  ['Speaker', { ckb: 'سپیکەر', ar: 'مكبر صوت' }],
  ['Mouse', { ckb: 'ماوس', ar: 'فأرة' }],
  ['Ports', { ckb: 'پۆرت', ar: 'منافذ' }],
  ['Port', { ckb: 'پۆرت', ar: 'منفذ' }],
  ['Pack', { ckb: 'پاکێج', ar: 'عبوة' }],
  ['for ', { ckb: 'بۆ ', ar: 'لـ' }],
];

/** Arabic-script-only titles → keep ar, invent en/ckb for storefront. */
const ARABIC_ONLY = [
  {
    match: /رنين من اللؤلؤ مقلد/i,
    en: 'Imitation Pearl Ring',
    ckb: 'ئەڵقەی مرواریی ساختە',
    arKeep: true,
  },
];

function splitColor(name) {
  const m = String(name || '').match(/^(.*?)\s*[—–-]\s*([A-Za-z]+)\s*$/);
  if (!m) return { base: String(name || '').trim(), color: null };
  return { base: m[1].trim(), color: m[2] };
}

function localizeBase(en, locale) {
  let out = en;
  for (const [phrase, loc] of PHRASES) {
    if (out.includes(phrase)) {
      out = out.replace(phrase, loc[locale]);
    }
  }
  return out;
}

function localizeTitle(en, locale) {
  const { base, color } = splitColor(en);
  let t = localizeBase(base, locale);
  if (color && COLORS[color]) {
    t = `${t} — ${COLORS[color][locale]}`;
  } else if (color) {
    t = `${t} — ${color}`;
  }
  return t.slice(0, 180);
}

const products = await prisma.product.findMany({
  where: { isAvailable: true, fulfillmentMode: 'DROPSHIP' },
  select: { id: true, nameEn: true, nameCkb: true, nameAr: true, summary: true },
});

let updated = 0;
let skipped = 0;
for (const p of products) {
  const enRaw = p.nameEn || '';
  const arabicHit = ARABIC_ONLY.find((r) => r.match.test(enRaw));
  let en = enRaw;
  let ckb;
  let ar;
  if (arabicHit) {
    en = arabicHit.en;
    ckb = arabicHit.ckb;
    ar = arabicHit.arKeep ? enRaw : localizeTitle(en, 'ar');
  } else {
    ckb = localizeTitle(en, 'ckb');
    ar = localizeTitle(en, 'ar');
  }
  if (en === p.nameEn && ckb === p.nameCkb && ar === p.nameAr) {
    skipped++;
    continue;
  }
  const summary = JSON.stringify({ en, ckb, ar });
  if (APPLY) {
    await prisma.product.update({
      where: { id: p.id },
      data: { nameEn: en, nameCkb: ckb, nameAr: ar, summary },
    });
  }
  updated++;
}

console.log(
  JSON.stringify(
    {
      total: products.length,
      updated,
      skipped,
      apply: APPLY,
      sample: products.slice(0, 3).map((p) => ({
        en: p.nameEn,
        ckb: localizeTitle(p.nameEn, 'ckb'),
        ar: localizeTitle(p.nameEn, 'ar'),
      })),
    },
    null,
    2,
  ),
);
if (!APPLY) console.log('[localize] re-run with APPLY=1 to write');
await prisma.$disconnect();
