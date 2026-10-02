import type { Request, Response } from 'express';
import { prisma } from '../db.js';
import { FUNNEL_STEP_SET, FUNNEL_STEPS, type IngestFunnelEvent } from '../analytics/funnelTaxonomy.js';
import { buildLeakReport, type LeakReport } from '../services/funnelLeakReport.js';

type BuyerAwareRequest = Request & {
  buyer?: { id: string; email?: string | null; phone?: string | null; name: string };
};

const BLOCKED_PROP_KEYS = /^(q|query|search|rewrittenQuery|phone|email|token|password|address|name)$/i;
const MAX_BATCH = 40;

function cleanStr(v: unknown, max = 120): string | null {
  if (v == null) return null;
  const s = String(v).trim();
  if (!s) return null;
  return s.slice(0, max);
}

function sanitizeProps(raw: unknown): Record<string, string | number | boolean | null> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const out: Record<string, string | number | boolean | null> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>).slice(0, 24)) {
    const key = String(k).slice(0, 40);
    if (BLOCKED_PROP_KEYS.test(key)) continue;
    if (typeof v === 'string') out[key] = v.slice(0, 120);
    else if (typeof v === 'number' && Number.isFinite(v)) out[key] = v;
    else if (typeof v === 'boolean') out[key] = v;
    else if (v == null) out[key] = null;
  }
  return Object.keys(out).length ? out : undefined;
}

function parseClientTs(raw: unknown): Date {
  const now = Date.now();
  if (typeof raw !== 'string' || !raw.trim()) return new Date(now);
  const t = Date.parse(raw);
  if (!Number.isFinite(t)) return new Date(now);
  // Clamp to ±2 days to avoid clock skew / abuse.
  if (Math.abs(t - now) > 2 * 24 * 60 * 60 * 1000) return new Date(now);
  return new Date(t);
}

function normalizeIncoming(body: unknown): IngestFunnelEvent[] {
  if (!body || typeof body !== 'object') return [];
  const b = body as Record<string, unknown>;
  if (Array.isArray(b.events)) {
    return b.events.filter((e) => e && typeof e === 'object') as IngestFunnelEvent[];
  }
  if (typeof b.name === 'string') {
    return [b as IngestFunnelEvent];
  }
  return [];
}

export class FunnelEventsController {
  /** POST /api/storefront/events — anonymous + optional buyer JWT */
  static async ingest(req: BuyerAwareRequest, res: Response) {
    try {
      const buyerId = req.buyer?.id ?? null;
      const incoming = normalizeIncoming(req.body).slice(0, MAX_BATCH);
      if (!incoming.length) {
        return res.status(400).json({ error: 'No events', errorKey: 'err_funnel_empty' });
      }

      const rows: Array<{
        name: string;
        sessionId: string | null;
        buyerId: string | null;
        source: string | null;
        utmSource: string | null;
        utmMedium: string | null;
        utmCampaign: string | null;
        creatorCode: string | null;
        sellerId: string | null;
        productId: string | null;
        categoryId: string | null;
        paymentMethod: string | null;
        locale: string | null;
        platform: string | null;
        appVersion: string | null;
        orderId: string | null;
        props: object | undefined;
        createdAt: Date;
      }> = [];

      for (const ev of incoming) {
        const name = cleanStr(ev.name, 64);
        if (!name || !FUNNEL_STEP_SET.has(name)) continue;
        const props = sanitizeProps(ev.props) || {};
        rows.push({
          name,
          sessionId: cleanStr(props.session_id, 64),
          buyerId,
          source: cleanStr(props.source, 64),
          utmSource: cleanStr(props.utm_source, 64),
          utmMedium: cleanStr(props.utm_medium, 64),
          utmCampaign: cleanStr(props.utm_campaign, 64),
          creatorCode: cleanStr(props.creator_code, 64),
          sellerId: cleanStr(props.seller_id, 64),
          productId: cleanStr(props.product_id, 64),
          categoryId: cleanStr(props.category_id, 64),
          paymentMethod: cleanStr(props.payment_method, 32),
          locale: cleanStr(props.locale, 16),
          platform: cleanStr(props.platform, 32),
          appVersion: cleanStr(props.app_version, 32),
          orderId: cleanStr(props.order_id, 64),
          props,
          createdAt: parseClientTs(ev.ts),
        });
      }

      if (!rows.length) {
        return res.status(400).json({
          error: 'No valid funnel step names',
          errorKey: 'err_funnel_invalid',
          allowed: [...FUNNEL_STEPS],
        });
      }

      const result = await prisma.funnelEvent.createMany({ data: rows });
      return res.status(202).json({ accepted: result.count });
    } catch (err) {
      console.warn('[funnel] ingest failed', (err as Error)?.message || err);
      // Soft-fail for clients — never block UX.
      return res.status(202).json({ accepted: 0, soft: true });
    }
  }

  /** GET /api/platform/funnel/summary?days=7 */
  static async summary(req: Request, res: Response) {
    try {
      const days = Math.min(90, Math.max(1, Number(req.query.days) || 7));
      const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
      const grouped = await prisma.funnelEvent.groupBy({
        by: ['name'],
        where: { createdAt: { gte: since } },
        _count: { _all: true },
      });
      const byName: Record<string, number> = {};
      for (const step of FUNNEL_STEPS) byName[step] = 0;
      for (const g of grouped) {
        byName[g.name] = g._count._all;
      }
      return res.json({ days, since: since.toISOString(), counts: byName, steps: FUNNEL_STEPS });
    } catch (err) {
      console.warn('[funnel] summary failed', (err as Error)?.message || err);
      return res.status(500).json({ error: 'Funnel summary failed', errorKey: 'err_funnel_summary' });
    }
  }

  /** GET /api/platform/funnel/leak-report?days=7 */
  static async leakReport(req: Request, res: Response) {
    try {
      const days = Math.min(90, Math.max(1, Number(req.query.days) || 7));
      const report = await buildLeakReport(days);
      return res.json(report);
    } catch (err) {
      console.warn('[funnel] leak-report failed', (err as Error)?.message || err);
      return res.status(500).json({ error: 'Leak report failed', errorKey: 'err_funnel_leak' });
    }
  }

  /** Internal helper for cron */
  static async runLeakReportJob(): Promise<LeakReport | null> {
    try {
      const report = await buildLeakReport(7);
      // eslint-disable-next-line no-console
      console.warn('[funnel][leak-report]', JSON.stringify(report));
      const webhook = String(process.env.FUNNEL_LEAK_WEBHOOK_URL || '').trim();
      if (webhook) {
        await fetch(webhook, {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({
            text: `Lani funnel leak report (${report.days}d): top leaks → ${
              report.topLeaks.map((l) => `${l.from}→${l.to} (−${Math.round(l.dropPct * 100)}%)`).join('; ') || 'none'
            }`,
            report,
          }),
        }).catch((e) => console.warn('[funnel] webhook failed', e?.message || e));
      }
      return report;
    } catch (err) {
      console.warn('[funnel] leak job failed', (err as Error)?.message || err);
      return null;
    }
  }
}
