/**
 * Built-in concept-centric lexicon: conceptId → { en, ckb, ar, latin }.
 * Zero-cost local synonyms for storefront /ai-search (see docs/ai-local.md).
 *
 * Extend via:
 *  - editing this file, or
 *  - server/data/concept-lexicon.extra.json (optional overlay)
 */
import type { ConceptLexicon } from './types.js';

export const BUILTIN_CONCEPT_LEXICON: ConceptLexicon = {
  sofa: {
    en: ['sofa', 'couch', 'sofa set'],
    ckb: ['سۆفا', 'سۆفە', 'قعدە'],
    ar: ['كنبة', 'كنب', 'مبل'],
    latin: ['sofaset', 'kanaba', 'kanape', 'qada', 'qade', 'kanbe', 'kanaba set', 'sofê', 'kanepe'],
    kmr: ['sofê', 'kanepe', 'qenepe'],
    hac: ['سۆفا']
  },
  chair: {
    en: ['chair', 'armchair'],
    ckb: ['کرسی', 'کورسی', 'کەرسی', 'صندلی'],
    ar: ['كرسي'],
    latin: ['kursi', 'korse', 'corse', 'sandali', 'kursiy', 'korsee', 'kursî'],
    kmr: ['kursî', 'kursi'],
    hac: ['کرسی']
  },
  table: {
    en: ['table', 'dining table'],
    ckb: ['مێز', 'میز', 'مێزی خواردن'],
    ar: ['طاولة'],
    latin: ['mez', 'meez', 'miz', 'mezxwardn', 'tavola', 'mase', 'mêz'],
    kmr: ['mase', 'mêz'],
    hac: ['مێز']
  },
  bed: {
    en: ['bed'],
    ckb: ['جێگا', 'جێگای خەوتن', 'تەخت', 'تخت'],
    ar: ['سرير'],
    latin: ['jegah', 'jega', 'takht', 'text', 'serir', 'texte', 'nivîn'],
    kmr: ['nivîn', 'texte'],
    hac: ['تەخت']
  },
  lamp: {
    en: ['lamp', 'light', 'pendant'],
    ckb: ['چراغ', 'چرای', 'ئاویز', 'لايت'],
    ar: ['مصباح'],
    latin: ['chiragh', 'chirag', 'chira', 'layt', 'lightbulb', 'çira', 'ronahî'],
    kmr: ['çira', 'ronahî'],
    hac: ['چراغ']
  },
  rug: {
    en: ['rug', 'carpet'],
    ckb: ['فەرش', 'موکێت', 'قالی'],
    ar: ['سجادة'],
    latin: ['farsh', 'fersh', 'sajada', 'moqet', 'qali', 'farş', 'xalîçe'],
    kmr: ['farş', 'xalîçe'],
    hac: ['فەرش']
  },
  mirror: {
    en: ['mirror'],
    ckb: ['ئاوێنە'],
    ar: ['مرآة'],
    latin: ['awena', 'ayene', 'mera', 'ayene'],
    kmr: ['ayene', 'awêne'],
    hac: ['ئاوێنە']
  },
  desk: {
    en: ['desk', 'office desk'],
    ckb: ['مێزی کار', 'مێزی ئۆفیس'],
    ar: ['مكتب'],
    latin: ['mezikar', 'maktab', 'officedesk', 'masa kar'],
    kmr: ['masa kar'],
    hac: ['مێزی کار']
  },
  shelf: {
    en: ['shelf', 'bookshelf'],
    ckb: ['ڕەف', 'کتێبخانە'],
    ar: ['رف', 'قفسه'],
    latin: ['ref', 'raft', 'ktebxane', 'refê'],
    kmr: ['ref', 'refê'],
    hac: ['ڕەف']
  },
  cabinet: {
    en: ['cabinet', 'sideboard', 'wardrobe'],
    ckb: ['کابینێت', 'گەنجە'],
    ar: ['خزانة', 'دولاب'],
    latin: ['kabinet', 'dolab', 'khazana', 'ganje', 'wardrobe', 'dolabê'],
    kmr: ['dolab', 'dolabê'],
    hac: ['گەنجە']
  },
  wood: {
    en: ['wood', 'wooden', 'oak', 'walnut'],
    ckb: ['دار', 'بلوط', 'گوێز'],
    ar: ['خشبي', 'خشب'],
    latin: []
  },
  velvet: {
    en: ['velvet'],
    ckb: ['مۆخمل'],
    ar: ['مخمل'],
    latin: []
  },
  green: {
    en: ['green', 'emerald'],
    ckb: ['سەوز'],
    ar: ['أخضر'],
    latin: []
  },
  gold: {
    en: ['gold', 'brass'],
    ckb: ['زێڕ'],
    ar: ['ذهبي', 'نحاسي'],
    latin: []
  },
  white: {
    en: ['white'],
    ckb: ['سپی'],
    ar: ['أبيض'],
    latin: []
  },
  black: {
    en: ['black'],
    ckb: ['ڕەش'],
    ar: ['أسود'],
    latin: []
  },
  storage: {
    en: ['storage'],
    ckb: ['کۆگا', 'خەزن'],
    ar: ['تخزين'],
    latin: []
  },
  bedroom: {
    en: ['bedroom'],
    ckb: ['ژووری خەوتن'],
    ar: ['غرفة نوم'],
    latin: []
  },
  living: {
    en: ['living', 'living room', 'salon'],
    ckb: ['ژووری دانیشتن'],
    ar: ['صالة'],
    latin: []
  },
  dining: {
    en: ['dining'],
    ckb: ['خواردن', 'ژووری خواردن'],
    ar: ['طعام'],
    latin: []
  },
  modern: {
    en: ['modern'],
    ckb: ['مۆدێرن'],
    ar: ['حديث'],
    latin: []
  },
  cheap: {
    en: ['cheap', 'deal', 'sale'],
    ckb: ['ھەرزان', 'داشکان', 'ارزان'],
    ar: ['رخيص', 'عرض'],
    latin: []
  },
  luxury: {
    en: ['luxury', 'vip'],
    ckb: ['لوکس', 'پریمیۆم'],
    ar: ['فاخر'],
    latin: []
  },
  phone: {
    // No brand tokens — they flood Prisma `contains` recall and collapse q=phone
    // into one ASIN clone stack before diversity can run.
    en: ['phone', 'mobile', 'smartphone', 'iphone'],
    ckb: ['مۆبایل', 'موبایل', 'تەلەفۆن', 'آیفون'],
    ar: ['هاتف', 'جوال'],
    latin: ['mobile', 'mobail', 'telephon', 'telefon', 'mobayl', 'iphone', 'mobîl', 'mobîlê'],
    kmr: ['mobîl', 'telefon', 'mobîlê'],
    hac: ['مۆبایل', 'تەلەفۆن']
  },
  perfume: {
    en: ['perfume', 'fragrance', 'cologne', 'eau de'],
    ckb: ['عەتر', 'بۆن'],
    ar: ['عطر', 'كولونيا'],
    latin: ['atr', 'atir', '3atr', '3atir', '3itr', 'itr', 'otr', '3etr', 'bon']
  },
  /** Footwear / shoes — cross-lingual + IQ Latin (foot, qadam, …). */
  footwear: {
    en: ['shoes', 'shoe', 'footwear', 'sneakers', 'sneaker', 'boots', 'boot', 'sandals', 'foot'],
    ckb: ['پێڵاو', 'کەوش', 'قۆندەرە', 'وەرزی', 'قەدەم'],
    ar: ['حذاء', 'احذية', 'أحذية', 'كفش', 'كوتشي'],
    latin: [
      'pelaw',
      'pêlaw',
      'heza',
      'kafsh',
      'kushi',
      'sneaker',
      'sneakers',
      'qadam',
      'qadem',
      'foot',
      'foota',
      'footwear'
    ]
  },
  bag: {
    en: ['bag'],
    ckb: ['جانتا', 'جانتای'],
    ar: ['حقيبة', 'كيف', 'كيس'],
    latin: ['janta', 'jante', 'keef', 'haqeeba']
  },
  watch: {
    en: ['watch'],
    ckb: ['کاتژمێر'],
    ar: ['ساعة', 'ساعة يد'],
    latin: ['katjmêr', 'katjmer', 'saa3a', 'sa3a', 'saa']
  },
  dress: {
    en: ['dress'],
    ckb: ['جلوبەرگ'],
    ar: ['فستان', 'كسوة'],
    latin: ['fistan', 'jilebareg', 'jilubarg', 'kiswa']
  },
  tv: {
    en: ['tv', 'television', 'smart tv'],
    ckb: ['تەلەفیزیۆن', 'تەلەفزیۆن'],
    ar: ['تلفزيون', 'تلفاز', 'شاشة'],
    latin: ['telefizyon', 'televizyon', 'telvizyon', 'smarttv']
  },
  fridge: {
    en: ['fridge', 'refrigerator'],
    ckb: ['ساردکەرەوە'],
    ar: ['ثلاجة'],
    latin: ['thallaja', 'sardkarewa', 'thalaja', 'refrigerator']
  },
  washer: {
    en: ['washer', 'washing machine'],
    ckb: ['ئامێری جل شۆردن'],
    ar: ['غسالة'],
    latin: ['ghasala', 'glshordn', 'washingmachine']
  },
  ac: {
    en: ['ac', 'air conditioner', 'conditioner'],
    ckb: ['سپلیت', 'ھەوا ساردکەر'],
    ar: ['مكيف'],
    latin: ['split', 'mukayef', 'hawasard', 'conditioner']
  },
  kids: {
    en: ['kids', 'children', 'baby'],
    ckb: ['منداڵ', 'کۆرپە'],
    ar: ['أطفال'],
    latin: ['mindal', 'atfal', 'korpe', 'baby']
  },
  kitchen: {
    en: ['kitchen'],
    ckb: ['چێشتخانە'],
    ar: ['مطبخ'],
    latin: ['cheshtxane', 'matbakh', 'ashpazxane']
  },
  bathroom: {
    en: ['bathroom'],
    ckb: ['حەمام'],
    ar: ['حمام'],
    latin: ['hamam', 'hemmam']
  },
  curtain: {
    en: ['curtain'],
    ckb: ['پەردە'],
    ar: ['ستارة'],
    latin: ['perda', 'sitara']
  },
  pillow: {
    en: ['pillow'],
    ckb: ['سەرین', 'بالشت'],
    ar: ['وسادة'],
    latin: ['sarin', 'balisht', 'wasada']
  },
  blanket: {
    en: ['blanket'],
    ckb: ['بەتانی'],
    ar: ['بطانية', 'لحاف'],
    latin: ['batani', 'lihaf', 'battaniya']
  },
  tasbih: {
    en: ['tasbih', 'beads', 'prayer beads', 'misbaha', 'rosary'],
    ckb: ['تەزبیح', 'تەزبیحی', 'تەسبیح', 'یادی خوا', 'یادیخوا', 'یادی خودا', 'یادیخودا'],
    ar: ['تسبیح', 'تسبحة', 'سبحة', 'سبحه', 'مسبحة', 'ذکر'],
    latin: [
      'yadyxwa',
      'yady xwa',
      'yadi xwa',
      'yadixwa',
      'yadikhwda',
      'yadi khwa',
      'yadi khuda',
      'yadikhuda',
      'yadi xuda',
      'yadixuda',
      'yadi xwaa',
      'yadixhwa',
      'zikr',
      'zekr',
      'dhikr',
      'thikr',
      'tesbih',
      'tesbeh',
      'tasbeeh',
      'tasbeha',
      'sebha',
      'subha',
      'misbaha',
      'mesbaha',
      'prayerbeads',
      'prayer bead',
      'sibha'
    ]
  },
  jewelry: {
    en: ['jewelry', 'jewellery', 'golden'],
    ckb: ['زێڕ', 'زیو'],
    ar: ['مجوهرات', 'فضة'],
    latin: ['zewar', 'zewr', 'mujawharat', 'zêr']
  },
  makeup: {
    en: ['makeup', 'cosmetics', 'beauty'],
    ckb: ['میکیاژ'],
    ar: ['مكياج'],
    latin: ['mekyaj', 'mikyaj', 'cosmetics']
  },
  toy: {
    en: ['toy', 'game'],
    ckb: ['یاری'],
    ar: ['لعبة'],
    latin: []
  },
  book: {
    en: ['book'],
    ckb: ['کتێب'],
    ar: ['كتاب'],
    latin: []
  },
  sport: {
    en: ['sport', 'fitness'],
    ckb: ['وەرزش'],
    ar: ['رياضة'],
    latin: []
  },
  tool: {
    en: ['tool', 'tools'],
    ckb: ['ئامراز'],
    ar: ['أداة'],
    latin: []
  },
  garden: {
    en: ['garden', 'outdoor'],
    ckb: ['باخچە'],
    ar: ['حديقة'],
    latin: []
  },
  laptop: {
    en: ['laptop', 'notebook', 'macbook'],
    ckb: ['لابتۆپ', 'لابتوب'],
    ar: ['حاسوب'],
    latin: ['labtop', 'notebook', 'macbook', 'hasub', 'laptap', 'laptob', 'labtob', 'labtopy']
  },
  charger: {
    en: ['charger'],
    ckb: ['شارژەر'],
    ar: ['شاحن'],
    latin: ['sharjer', 'shahin']
  },
  earbuds: {
    en: ['earbuds', 'headphones', 'airpods'],
    ckb: ['گوێچکە'],
    ar: ['سماعات'],
    latin: ['guychka', 'airpods', 'headphones']
  },
  olive: {
    en: ['olive oil'],
    ckb: ['زەیتی زەیتوون'],
    ar: ['زيت زيتون'],
    latin: ['zaitoon', 'zeytun']
  },
  dates: {
    en: ['dates'],
    ckb: ['خورما'],
    ar: ['تمر'],
    latin: ['khurma', 'tamr', 'hurma']
  },
  wrap: {
    en: ['wrap', 'wrapping', 'packing', 'packaging', 'gift wrap', 'giftwrap'],
    ckb: ['لپەکردن', 'لپە کردن'],
    ar: ['تغليف', 'تغليف هدايا'],
    latin: ['lapekrdn', 'lepekrdn', 'lpekrdn', 'lape krdn', 'wrapping', 'packing', 'packaging', 'giftwrap', 'gift wrap']
  },
  cushion: {
    en: ['cushion', 'throw pillow', 'pillow cover', 'throw'],
    ckb: ['رووکەش', 'رووکەشی'],
    ar: ['غطاء وسادة', 'كوشن'],
    latin: ['pillowcover', 'rukesh', 'rukeshy', 'balishtcover']
  }
};

/**
 * Legacy concept ids still referenced in smoke tests / old aliases → canonical id.
 * Indexed under both names; resolve prefers the canonical id.
 */
export const CONCEPT_ID_ALIASES: Record<string, string> = {
  shoes: 'footwear'
};
