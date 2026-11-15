/**
 * Buyer engagement push. Order-status alerts stay in buyerPush.ts.
 *
 * Rule:
 * 1. Only buyers who registered a device token (they allowed alerts).
 * 2. One marketing note per buyer per Asia/Baghdad day.
 * 3. 11:05 Baghdad, Friday: weekly shop note. Token refreshed in the last 14 days.
 * 4. 11:05 Baghdad, other days: daily shop note. Token refreshed in the last 7 days.
 * 5. 17:05 Baghdad: inactive note. Token last refreshed 7–60 days ago, no order
 *    in 7 days, and no inactive note in the last 7 days. Skipped if they already
 *    got a marketing note today.
 * 6. Public lane, active account, no pending deletion. At most 400 buyers a run.
 * 7. Copy does not invent a discount. It points at the shop or the deals tab.
 */
import { prisma } from '../db.js';
import { isFcmConfigured, sendFcm } from './fcmSend.js';
import { BUYER_ORDER_CHANNEL } from './buyerPush.js';
import {
  ntfyConfigured,
  ntfyTopicForBuyer,
  sendNtfy
} from './ntfyPush.js';

type Lang = 'en' | 'ckb' | 'ar' | 'bad';
type Kind = 'daily' | 'weekly' | 'inactive';

type Copy = Record<Lang, { title: string; body: string }>;

const DAILY: Copy[] = [
  {
    en: {
      title: 'New on Lani Center',
      body: 'Open the shop and see what sellers added today.'
    },
    ckb: {
      title: 'کاڵای نوێ',
      body: 'ئەمڕۆ سەیری فرۆشگای Lani Center بکە.'
    },
    ar: {
      title: 'جديد في Lani Center',
      body: 'افتح المتجر وشاهد ما أضافه البائعون اليوم.'
    },
    bad: {
      title: 'کاڵایێت نوێ',
      body: 'ئەڤرۆ بچۆ فرۆشگەها Lani Center.'
    }
  },
  {
    en: {
      title: 'Wholesale and retail',
      body: 'Both prices are in the shop, in IQD.'
    },
    ckb: {
      title: 'نرخی کۆ و تاک',
      body: 'هەردوو نرخ لە فرۆشگای Lani Center بە دینار ئامادەن.'
    },
    ar: {
      title: 'جملة ومفرد',
      body: 'السعران موجودان في المتجر بالدينار.'
    },
    bad: {
      title: 'بهایێ کۆم و تاک',
      body: 'هەر دوو بها د فرۆشگەها Lani Center دا ب دینارێ ئامادەنە.'
    }
  },
  {
    en: {
      title: 'Your favourites',
      body: 'Saved items are still in the shop.'
    },
    ckb: {
      title: 'دڵخوازەکانت',
      body: 'کاڵا دڵخوازەکانت لە Lani Center بەردەستن.'
    },
    ar: {
      title: 'مفضلاتك',
      body: 'العناصر المحفوظة ما زالت في المتجر.'
    },
    bad: {
      title: 'دڵخوازێت تە',
      body: 'کاڵایێت دڵخوازێت تە د Lani Center دا بەردەستە.'
    }
  },
  {
    en: {
      title: 'Deals',
      body: 'Open the deals tab and pick something.'
    },
    ckb: {
      title: 'ئۆفەرەکان',
      body: 'بەشی ئۆفەرەکان بکەرەوە و کاڵا هەڵبژێرە.'
    },
    ar: {
      title: 'العروض',
      body: 'افتح تب العروض واختر ما تريد.'
    },
    bad: {
      title: 'ئۆفەر',
      body: 'تابا ئۆفەران ڤەکە و کاڵایەکێ هەلبژێرە.'
    }
  },
  {
    en: {
      title: 'Local sellers',
      body: 'Shops from Iraq and Kurdistan are open on Lani Center.'
    },
    ckb: {
      title: 'فرۆشیارە خۆماڵییەکان',
      body: 'فرۆشیارەکانی عێراق و کوردستان لە Lani Center ئامادەن.'
    },
    ar: {
      title: 'بائعون محليون',
      body: 'متاجر العراق وكردستان مفتوحة في Lani Center.'
    },
    bad: {
      title: 'فرۆشیارێت خۆماڵی',
      body: 'فرۆشیارێت عێراق و کوردستانێ د Lani Center دا ئامادەنە.'
    }
  },
  {
    en: {
      title: 'Still open',
      body: 'The shop is open. Take a look when you have a minute.'
    },
    ckb: {
      title: 'فرۆشگا کراوەیە',
      body: 'کاتێکت هەبوو سەیری Lani Center بکە.'
    },
    ar: {
      title: 'المتجر مفتوح',
      body: 'المتجر مفتوح. ألق نظرة حين يتسع وقتك.'
    },
    bad: {
      title: 'فرۆشگە ڤەکرییە',
      body: 'دەمێ تە هەبوو، سەحکە Lani Center.'
    }
  }
];

const WEEKLY: Copy = {
  en: {
    title: 'This week on Lani Center',
    body: 'Open deals and see what is new this week.'
  },
  ckb: {
    title: 'ئەم هەفتەیە',
    body: 'ئۆفەر و کاڵا نوێیەکانی ئەم هەفتەیە ببینە.'
  },
  ar: {
    title: 'هذا الأسبوع',
    body: 'افتح العروض وشاهد جديد هذا الأسبوع.'
  },
  bad: {
    title: 'ئەڤ هەفتەیە',
    body: 'ئۆفەر و کاڵایێت نوێ یێت ئەڤ هەفتەیێ ببینە.'
  }
};

const INACTIVE: Copy = {
  en: {
    title: 'We have not seen you',
    body: 'Lani Center is still open. Come back and look around.'
  },
  ckb: {
    title: 'ماوەیەکە نەتهاتوویت',
    body: 'فرۆشگای Lani Center چاوەڕێتە. سەیرێکی بکە.'
  },
  ar: {
    title: 'اشتقنا لك',
    body: 'Lani Center ما زال مفتوحاً. ارجع وألق نظرة.'
  },
  bad: {
    title: 'دەمەکە تۆ نەهاتی',
    body: 'فرۆشگەها Lani Center چاڤەڕێیا تەیە. سەحکە.'
  }
};

const DAY_MS = 24 * 60 * 60 * 1000;
const MAX_BUYERS = 400;

function baghdadParts(now = new Date()): { ymd: string; weekday: number } {
  const fmt = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Baghdad',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    weekday: 'short'
  });
  const parts = fmt.formatToParts(now);
  const get = (type: string) => parts.find((p) => p.type === type)?.value || '';
  const ymd = `${get('year')}-${get('month')}-${get('day')}`;
  const weekday = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].indexOf(
    get('weekday')
  );
  return { ymd, weekday: weekday < 0 ? 0 : weekday };
}

function langOf(raw?: string | null): Lang {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v === 'bad' || v.startsWith('hac') || v.includes('badini')) return 'bad';
  if (v.startsWith('ckb') || v.startsWith('ku')) return 'ckb';
  return 'en';
}

function copyFor(kind: Kind, lang: Lang, dayIndex: number): { title: string; body: string } {
  const row =
    kind === 'weekly'
      ? WEEKLY
      : kind === 'inactive'
        ? INACTIVE
        : DAILY[dayIndex % DAILY.length];
  return row[lang] || row.en;
}

function routeFor(kind: Kind): string {
  return kind === 'inactive' ? '/' : '/deals';
}

async function alreadySent(key: string): Promise<boolean> {
  const row = await prisma.setting.findUnique({ where: { key } }).catch(() => null);
  return Boolean(row);
}

async function markSent(key: string, value: string): Promise<void> {
  await prisma.setting.upsert({
    where: { key },
    create: { key, value },
    update: { value }
  });
}

type BuyerBucket = {
  buyerId: string;
  lang: string;
  seenAt: Date;
  tokens: string[];
};

async function buckets(since: Date): Promise<Map<string, BuyerBucket>> {
  const rows = await prisma.buyerDeviceToken.findMany({
    where: {
      updatedAt: { gte: since },
      buyer: {
        isActive: true,
        dataLane: 'PUBLIC',
        deletionRequestedAt: null
      }
    },
    select: { buyerId: true, token: true, lang: true, updatedAt: true }
  });
  const map = new Map<string, BuyerBucket>();
  for (const row of rows) {
    const cur = map.get(row.buyerId);
    if (!cur) {
      map.set(row.buyerId, {
        buyerId: row.buyerId,
        lang: row.lang,
        seenAt: row.updatedAt,
        tokens: [row.token]
      });
      continue;
    }
    cur.tokens.push(row.token);
    if (row.updatedAt > cur.seenAt) {
      cur.seenAt = row.updatedAt;
      cur.lang = row.lang;
    }
  }
  return map;
}

async function buyersWithRecentOrders(ids: string[], since: Date): Promise<Set<string>> {
  const out = new Set<string>();
  for (let i = 0; i < ids.length; i += 200) {
    const slice = ids.slice(i, i + 200);
    const rows = await prisma.order.findMany({
      where: { buyerId: { in: slice }, createdAt: { gte: since } },
      select: { buyerId: true },
      distinct: ['buyerId']
    });
    for (const row of rows) {
      if (row.buyerId) out.add(row.buyerId);
    }
  }
  return out;
}

async function sendOne(opts: {
  buyerId: string;
  tokens: string[];
  lang: Lang;
  kind: Kind;
  dayIndex: number;
}): Promise<string[]> {
  const copy = copyFor(opts.kind, opts.lang, opts.dayIndex);
  const data = {
    type: 'campaign',
    kind: opts.kind,
    route: routeFor(opts.kind),
    audience: 'buyer',
    app: 'buyer',
    title: copy.title,
    body: copy.body
  };
  if (ntfyConfigured()) {
    try {
      await sendNtfy({
        topic: ntfyTopicForBuyer(opts.buyerId),
        title: copy.title,
        body: copy.body,
        data,
        priority: 3
      });
    } catch (err: any) {
      console.warn('[engagement] ntfy failed', err?.message || err);
    }
  }
  const stale: string[] = [];
  if (!isFcmConfigured()) return stale;
  for (const token of opts.tokens) {
    const result = await sendFcm({
      token,
      title: copy.title,
      body: copy.body,
      data,
      channelId: BUYER_ORDER_CHANNEL,
      sound: 'default'
    });
    if (result === 'gone') stale.push(token);
  }
  return stale;
}

async function runKind(kind: Kind, now: Date): Promise<{ sent: number; skipped: number }> {
  const { ymd, weekday } = baghdadParts(now);
  const lockKey = `push:batch:${kind}:${ymd}`;
  if (await alreadySent(lockKey)) return { sent: 0, skipped: 0 };

  const since60 = new Date(now.getTime() - 60 * DAY_MS);
  const since14 = new Date(now.getTime() - 14 * DAY_MS);
  const since7 = new Date(now.getTime() - 7 * DAY_MS);
  const all = await buckets(since60);

  let picked: BuyerBucket[] = [];
  if (kind === 'daily') {
    picked = [...all.values()].filter((b) => b.seenAt >= since7);
  } else if (kind === 'weekly') {
    picked = [...all.values()].filter((b) => b.seenAt >= since14);
  } else {
    const idle = [...all.values()].filter((b) => b.seenAt < since7);
    const ordered = await buyersWithRecentOrders(
      idle.map((b) => b.buyerId),
      since7
    );
    picked = idle.filter((b) => !ordered.has(b.buyerId));
  }

  let sent = 0;
  let skipped = 0;
  const stale: string[] = [];
  for (const buyer of picked) {
    if (sent >= MAX_BUYERS) break;
    const dayKey = `push:mkt:${buyer.buyerId}`;
    const dayRow = await prisma.setting.findUnique({ where: { key: dayKey } }).catch(() => null);
    if (dayRow?.value === ymd) {
      skipped += 1;
      continue;
    }
    if (kind === 'inactive') {
      const idleKey = `push:idle:${buyer.buyerId}`;
      const idleRow = await prisma.setting
        .findUnique({ where: { key: idleKey } })
        .catch(() => null);
      if (idleRow?.value) {
        const last = Date.parse(idleRow.value);
        if (Number.isFinite(last) && now.getTime() - last < 7 * DAY_MS) {
          skipped += 1;
          continue;
        }
      }
    }
    const gone = await sendOne({
      buyerId: buyer.buyerId,
      tokens: buyer.tokens,
      lang: langOf(buyer.lang),
      kind,
      dayIndex: weekday
    });
    stale.push(...gone);
    await markSent(dayKey, ymd);
    if (kind === 'inactive') {
      await markSent(`push:idle:${buyer.buyerId}`, now.toISOString());
    }
    sent += 1;
  }

  if (stale.length) {
    await prisma.buyerDeviceToken.deleteMany({ where: { token: { in: stale } } });
  }
  if (sent < MAX_BUYERS || picked.length <= MAX_BUYERS) {
    await markSent(lockKey, String(sent));
  }
  return { sent, skipped };
}

/** Hourly tick. Sends only at 11:05 (daily or weekly) and 17:05 (inactive). */
export async function runBuyerEngagementPush(now = new Date()): Promise<void> {
  const hourFmt = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Baghdad',
    hour: '2-digit',
    hourCycle: 'h23'
  });
  const hour = Number(hourFmt.format(now));
  const { weekday } = baghdadParts(now);
  if (hour === 11) {
    const kind: Kind = weekday === 5 ? 'weekly' : 'daily';
    const result = await runKind(kind, now);
    if (result.sent > 0) console.log('[engagement]', kind, result);
    return;
  }
  if (hour === 17) {
    const result = await runKind('inactive', now);
    if (result.sent > 0) console.log('[engagement] inactive', result);
  }
}

export function startBuyerEngagementSchedule(): void {
  import('node-cron')
    .then((cron) => {
      cron.schedule('5 * * * *', () => {
        void runBuyerEngagementPush().catch((err) => {
          console.warn('[engagement] run failed', err?.message || err);
        });
      });
      console.log('[engagement] scheduled 11:05 and 17:05 Asia/Baghdad');
    })
    .catch((err) => {
      console.warn('[engagement] node-cron unavailable', err?.message || err);
    });
}
