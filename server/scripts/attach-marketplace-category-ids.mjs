#!/usr/bin/env node
/**
 * Attach categoryId for dropship/demo products that only have a legacy
 * category string (or none). Prefer platform leaf categories (sellerId null).
 *
 * Usage: node scripts/attach-marketplace-category-ids.mjs
 *        APPLY=1 node scripts/attach-marketplace-category-ids.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

const ALIASES = new Map([
  ['marketplace', 'Phone Accessories'],
  ['electronics', 'Phone Accessories'],
  ['computers', 'Laptops'],
  ['home', 'Dining & Kitchen'],
  ['home & kitchen', 'Dining & Kitchen'],
  ['kitchen', 'Cookware'],
  ['beauty', 'Personal Care'],
  ['fashion', 'Clothing'],
  ['sports', 'Fitness'],
  ['toys', 'Toys & Games'],
  ['books', 'School Supplies'],
  ['office', 'School Supplies'],
  ['smart home', 'Phone Accessories'],
  ['automotive', 'Car Accessories'],
  ['footwear', 'Shoes'],
  ['bags', 'Bags'],
  ['watches', 'Watches'],
]);

function norm(s) {
  return String(s || '')
    .trim()
    .toLowerCase()
    .replace(/\s+/g, ' ');
}

/** Pick a leaf from title/brand when category string is generic. */
function inferLeafName(nameEn, brand) {
  const t = `${nameEn} ${brand}`.toLowerCase();
  if (/lego|hot wheels|barbie|nerf|mattel|fisher|uno|toy|play-?doh|crayola|gift pack/.test(t))
    return 'Toys & Games';
  if (/book|o'?reilly|wiley|penguin|novel|guide|exam|cpa /.test(t)) return 'School Supplies';
  if (/kindle|fire hd|tablet|ipad|echo|scribe/.test(t)) return 'Tablets';
  if (/macbook|laptop|notebook/.test(t)) return 'Laptops';
  if (/iphone|pixel|galaxy s|smartphone/.test(t)) return 'Smartphones';
  if (/airpods|earbud|headphone|wf-1000|buds|speaker|jbl|roku|\btv\b/.test(t))
    return 'Speakers & Headphones';
  if (/care|shampoo|cream|serum|brush|mascara|lipstick|moisturizer|ointment|olay|nivea|dove|cerave|aquaphor|maybelline|l.?oreal|burt.?s|eucerin|neutrogena/.test(t))
    return 'Personal Care';
  if (/cook|pan|pot|knife|kitchen|ninja|instant pot|oxo|air fryer|scrub|sponge|scotch-?brite|cuisinart|pyrex|blender|food processor|food storage|mixer|toaster|kettle|coffee maker|skillet|lodge|cast iron|griddle|peeler|bakeware/.test(t))
    return 'Cookware';
  if (/post-?it|sticky notes|packaging tape|sharpie|bic |moleskine|pilot |stationery|office supply/.test(t))
    return 'School Supplies';
  if (/charger|cable|case|anker|phone accessor/.test(t)) return 'Phone Accessories';
  if (/shoe|sneaker|boot|sandal/.test(t)) return 'Shoes';
  if (/shirt|dress|pant|jacket|clothing|hoodie/.test(t)) return 'Clothing';
  if (/dining|plate|mug|bowl/.test(t)) return 'Dining & Kitchen';
  if (/fitness|yoga|dumbbell|bike|yeti|hydro flask|fitbit|garmin/.test(t)) return 'Fitness';
  if (/\b(car|auto|vehicle)\b/.test(t) && !/hot wheels|toy/.test(t)) return 'Car Accessories';
  if (/camp|tent|hike/.test(t)) return 'Camping & Hiking';
  if (/desk|chair|office/.test(t)) return 'Office Furniture';
  if (/dyson|vacuum|shark/.test(t)) return 'Small Appliances';
  if (/ball|sport|jersey/.test(t)) return 'Team Sports';
  return 'Phone Accessories';
}

async function main() {
  const leaves = await prisma.category.findMany({
    where: { sellerId: null, isLeaf: true },
    select: { id: true, nameEn: true, nameCkb: true, nameAr: true },
  });
  if (!leaves.length) {
    console.error('[attach] no platform leaf categories — seed platform taxonomy first');
    process.exit(1);
  }

  const byName = new Map();
  for (const c of leaves) {
    for (const n of [c.nameEn, c.nameCkb, c.nameAr]) {
      const k = norm(n);
      if (k && !byName.has(k)) byName.set(k, c);
    }
  }

  const prefer = [
    'phone accessories',
    'tablets',
    'personal care',
    'dining & kitchen',
  ];
  let fallback = null;
  for (const key of prefer) {
    if (byName.has(key)) {
      fallback = byName.get(key);
      break;
    }
  }
  if (!fallback) {
    fallback =
      leaves.find((c) => /phone|tablet|accessor/i.test(c.nameEn)) || leaves[0];
  }

  console.log(
    `[attach] platform leaves=${leaves.length} fallback=${fallback.nameEn} (${fallback.id}) dryRun=${!APPLY}`,
  );
  console.log(
    `[attach] sample leaves: ${leaves
      .slice(0, 12)
      .map((c) => c.nameEn)
      .join(' | ')}`,
  );

  const products = await prisma.product.findMany({
    where: process.env.FORCE === '1'
      ? { isAvailable: true }
      : { categoryId: null, isAvailable: true },
    select: { id: true, category: true, brand: true, nameEn: true },
  });

  let linked = 0;
  const counts = new Map();

  const genericSeed = new Set([
    'electronics',
    'marketplace',
    'amazon',
    'phone accessories',
    'general',
    'uncategorized',
    '',
  ]);

  for (const p of products) {
    const raw = norm(p.category);
    // Title wins — generic seed strings like Electronics/Phone Accessories
    // must not pin kitchen goods under phone (breaks q=phone relevance).
    let leafName = inferLeafName(p.nameEn, p.brand);
    if (leafName === 'Phone Accessories') {
      const aliased = ALIASES.get(raw);
      if (aliased && !genericSeed.has(raw)) leafName = aliased;
    }
    const hit = byName.get(norm(leafName)) || fallback;
    counts.set(hit.nameEn, (counts.get(hit.nameEn) || 0) + 1);
    if (APPLY) {
      await prisma.product.update({
        where: { id: p.id },
        data: { categoryId: hit.id, category: hit.nameEn },
      });
    }
    linked += 1;
  }

  console.log(`[attach] ${APPLY ? 'updated' : 'would update'}=${linked}`);
  for (const [name, n] of [...counts.entries()].sort((a, b) => b[1] - a[1])) {
    console.log(`  ${name}: ${n}`);
  }
  if (!APPLY) console.log('[attach] re-run with APPLY=1 to write');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
