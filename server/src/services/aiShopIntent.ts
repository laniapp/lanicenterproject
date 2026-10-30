/** Pure shopping-chat routing. No database. */

export type ShopFollow =
  | { kind: 'qty'; qty: number }
  | { kind: 'cheaper' }
  | { kind: 'remove' }
  | { kind: 'reorder' }
  | { kind: 'cancel' }
  | { kind: 'return' }
  | { kind: 'compare' }
  | { kind: 'reviews' }
  | { kind: 'best' }
  | { kind: 'wishlist' }
  | { kind: 'plan' }
  | { kind: 'upgrade' }
  | { kind: 'forget' }
  | { kind: 'budget'; iqd: number }
  | { kind: 'coupon'; code: string }
  | { kind: 'address' }
  | { kind: 'track' };

const WORD_QTY: Record<string, number> = {
  one: 1,
  two: 2,
  three: 3,
  four: 4,
  five: 5,
  یەک: 1,
  دوو: 2,
  سێ: 3,
  چوار: 4,
  پێنج: 5,
};

export function parseQty(message: string): number | null {
  const t = message.trim();
  const digits = t.match(/(?:^|\s)(\d{1,3})(?:\s|$)/);
  if (digits) {
    const n = Number(digits[1]);
    if (n >= 1 && n <= 99) return n;
  }
  const lower = t.toLowerCase();
  for (const [word, n] of Object.entries(WORD_QTY)) {
    if (lower.includes(word) || t.includes(word)) return n;
  }
  return null;
}

export function parseBudgetIqd(message: string): number | null {
  const m = message.replace(/[,٬]/g, '').match(/(\d{4,8})/);
  if (!m) return null;
  const n = Number(m[1]);
  if (!Number.isFinite(n) || n < 1000 || n > 50_000_000) return null;
  return n;
}

/** Short public piece of an order id, such as C355DBF. */
export function extractOrderCode(message: string): string | null {
  const sku = message.match(/\b(LC-[0-9A-Fa-f]{4,})\b/);
  if (sku) return sku[1].toUpperCase();
  const hex = message.match(/\b([0-9A-Fa-f]{6,8})\b/);
  if (hex) return hex[1].toUpperCase();
  return null;
}

/** Latin Sorani with spaces and y/i, such as "tkaya hally bwashena". */
function looksLikeLatinCancel(raw: string): boolean {
  const folded = raw
    .toLowerCase()
    .replace(/[^a-z]/g, '')
    .replace(/y/g, 'i');
  return /washen|bwashe|helwes|halbwa|hallbwa/.test(folded);
}

export function parseShopFollow(message: string): ShopFollow | null {
  const raw = message.trim();
  const t = raw.toLowerCase();
  if (!raw || raw.length > 180) return null;
  if (/forget|بیستەوە|بیرم مەکە|له‌بیر بکە|لەبیر بکە/i.test(raw)) return { kind: 'forget' };
  if (/(coupon|کۆپۆن|کۆد)\s+([A-Za-z0-9-]{2,24})/i.test(raw)) {
    const code = raw.match(/(?:coupon|کۆپۆن|کۆد)\s+([A-Za-z0-9-]{2,24})/i)?.[1] || '';
    if (code) return { kind: 'coupon', code: code.toUpperCase() };
  }
  if (/(under|below|ژێر|کەمتر لە|less than)\s*[\d,٬]{4,}/i.test(raw)) {
    const iqd = parseBudgetIqd(raw);
    if (iqd) return { kind: 'budget', iqd };
  }
  if (/(compare|بەراورد|به‌راورد)/i.test(raw)) return { kind: 'compare' };
  if (/(review|reviews|هەڵسەنگاندن|ڕای کڕیار)/i.test(raw)) return { kind: 'reviews' };
  if (/(which should i buy|best for me|کام باشتر|باشترین بۆ من|کامێ باشتر)/i.test(raw)) {
    return { kind: 'best' };
  }
  if (/(cheaper|the cheap one|هەرزانتر|ئەرزانتر)/i.test(raw)) return { kind: 'cheaper' };
  if (/(remove it|delete it|لابە|لاببە|سڕینەوە لە سەبەت)/i.test(raw)) return { kind: 'remove' };
  if (/(reorder|order again|دووبارە داوا|هەمان داوا)/i.test(raw)) return { kind: 'reorder' };
  if (/(cancel (the |my )?order|هەڵ.{0,2}ەش)/i.test(raw) || looksLikeLatinCancel(raw)) {
    return { kind: 'cancel' };
  }
  if (/(return (the |my )?order|گەڕاندنەوە)/i.test(raw)) return { kind: 'return' };
  if (/(where is my order|track|شوێنی داواکاری|داواکارییەکەم لە کوێ|dawakar.*ku[eê]|le kuwaye)/i.test(raw)) {
    return { kind: 'track' };
  }
  if (/(wishlist|دڵخواز)/i.test(raw) && /(add|remove|زیاد|لاب)/i.test(raw)) return { kind: 'wishlist' };
  if (/(what plan|my plan|پلانی من|چ پلان)/i.test(raw)) return { kind: 'plan' };
  if (/(upgrade|بەرزکردنەوە|market plus|مارکێت پڵەس)/i.test(raw) && /(buy|upgrade|وەربگر|بەرز)/i.test(raw)) {
    return { kind: 'upgrade' };
  }
  if (/(address|ناونیشان)/i.test(raw) && /(pick|choose|هەڵبژ|گۆڕ)/i.test(raw)) return { kind: 'address' };
  if (/(two of|2 of|دوو دانە|دوو لەوان)/i.test(raw) || /^(دوو|two|2)$/i.test(t)) {
    const qty = parseQty(raw) || 2;
    return { kind: 'qty', qty };
  }
  if (/(of those|of them|ئەوە|ئەوانە)/i.test(raw)) {
    const qty = parseQty(raw);
    if (qty) return { kind: 'qty', qty };
  }
  return null;
}

export function isResearchFollow(follow: ShopFollow | null): boolean {
  return follow?.kind === 'compare' || follow?.kind === 'reviews' || follow?.kind === 'best';
}

/** Problems that mean the Kurdish reply is not native enough. */
export function kurdishReplyProblems(locale: string, text: string): string[] {
  const problems: string[] = [];
  if (/[كيىةأإؤ]/.test(text)) problems.push('arabic-letter');
  if ((locale === 'bad' || locale === 'hac') && /(ەکە|ەکان|دە[کگچنبرڤزو])/u.test(text)) {
    problems.push('sorani-in-badini');
  }
  return problems;
}

/** IQD-sized numbers in a reply that were not in the allowed fact list. */
export function inventedPrices(reply: string, allowed: number[]): number[] {
  const found = new Set<number>();
  const re = /\d{1,3}(?:[,٬]\d{3})+|\d{4,8}/g;
  for (const hit of reply.match(re) || []) {
    const n = Number(hit.replace(/[,٬]/g, ''));
    if (!Number.isFinite(n) || n < 1000) continue;
    const ok = allowed.some((a) => Math.abs(a - n) <= 1);
    if (!ok) found.add(n);
  }
  return [...found];
}

export function parseMemoryHints(message: string): {
  budgetIqd?: number;
  city?: string;
  size?: string;
  rejectBrand?: string;
  likeBrand?: string;
} {
  const out: {
    budgetIqd?: number;
    city?: string;
    size?: string;
    rejectBrand?: string;
    likeBrand?: string;
  } = {};
  if (/(budget|بودجە|بودجێ)/i.test(message)) {
    const iqd = parseBudgetIqd(message);
    if (iqd) out.budgetIqd = iqd;
  }
  const under = message.match(/(?:under|below|ژێر)\s*([\d,٬]{4,})/i);
  if (under) {
    const iqd = parseBudgetIqd(under[0]);
    if (iqd) out.budgetIqd = iqd;
  }
  const city = message.match(/\b(erbil|hawler|duhok|duhok|slemani|sulaymaniyah|zakho|دهۆک|هەولێر|سلێمانی|زاخۆ)\b/i);
  if (city) out.city = city[1];
  const size = message.match(/\bsize\s+([xsmlXSML]{1,3}|\d{2})\b|قەبارە\s+([xsmlXSML\d]{1,3})/i);
  if (size) out.size = (size[1] || size[2] || '').toUpperCase();
  const reject = message.match(/(?:no|not|نە|نا)\s+([A-Za-z][A-Za-z0-9]{2,20})/i);
  if (reject && /no |not |نەو/i.test(message)) out.rejectBrand = reject[1];
  return out;
}
