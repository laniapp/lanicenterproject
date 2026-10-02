import { prisma } from '../db.js';
import { FUNNEL_STEPS } from '../analytics/funnelTaxonomy.js';

export type LeakStep = {
  from: string;
  to: string;
  fromCount: number;
  toCount: number;
  /** Fraction lost from → to (0–1). Positive = drop. */
  dropPct: number;
};

export type LeakReport = {
  days: number;
  since: string;
  generatedAt: string;
  counts: Record<string, number>;
  steps: typeof FUNNEL_STEPS;
  transitions: LeakStep[];
  /** Transitions losing >40% of prior step volume (when prior ≥ 20 events). */
  topLeaks: LeakStep[];
};

export async function buildLeakReport(days = 7): Promise<LeakReport> {
  const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
  const grouped = await prisma.funnelEvent.groupBy({
    by: ['name'],
    where: { createdAt: { gte: since } },
    _count: { _all: true },
  });

  const counts: Record<string, number> = {};
  for (const step of FUNNEL_STEPS) counts[step] = 0;
  for (const g of grouped) counts[g.name] = g._count._all;

  const transitions: LeakStep[] = [];
  for (let i = 0; i < FUNNEL_STEPS.length - 1; i++) {
    const from = FUNNEL_STEPS[i];
    const to = FUNNEL_STEPS[i + 1];
    const fromCount = counts[from] || 0;
    const toCount = counts[to] || 0;
    const dropPct = fromCount > 0 ? Math.max(0, 1 - toCount / fromCount) : 0;
    transitions.push({ from, to, fromCount, toCount, dropPct });
  }

  const topLeaks = transitions
    .filter((t) => t.fromCount >= 20 && t.dropPct > 0.4)
    .sort((a, b) => b.dropPct - a.dropPct)
    .slice(0, 3);

  return {
    days,
    since: since.toISOString(),
    generatedAt: new Date().toISOString(),
    counts,
    steps: FUNNEL_STEPS,
    transitions,
    topLeaks,
  };
}

export function startFunnelLeakSchedule(): void {
  import('node-cron')
    .then((cron) => {
      // Sundays 09:00 Asia/Baghdad (process TZ is Baghdad).
      cron.schedule('0 9 * * 0', () => {
        import('../modules/funnelEventsController.js')
          .then(({ FunnelEventsController }) => FunnelEventsController.runLeakReportJob())
          .catch((err) => console.warn('[funnel] scheduled leak failed', err?.message || err));
      });
      console.info('[funnel] leak-report schedule started (Sun 09:00 Baghdad)');
    })
    .catch((err) => console.warn('[funnel] node-cron unavailable', err?.message || err));
}
