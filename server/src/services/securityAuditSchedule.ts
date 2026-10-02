import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { prisma } from '../db.js';
import type { AuditFinding } from './securityAuditService.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function sellerIdFromSettingKey(key: string): string | null {
  const m = String(key || '').match(/^(?:seller|org):([^:]+):/);
  return m?.[1] || null;
}

async function readSellerSetting(sellerId: string, key: string): Promise<string> {
  try {
    for (const k of [`seller:${sellerId}:${key}`, `org:${sellerId}:${key}`, key]) {
      const row = await (prisma as any).setting.findUnique({
        where: { key: k },
        select: { value: true }
      });
      const v = String(row?.value ?? '').trim();
      if (v) return v;
    }
    return '';
  } catch {
    return '';
  }
}

async function listScheduledSellers(): Promise<Array<{ sellerId: string; targetUrl: string }>> {
  try {
    const rows = await (prisma as any).setting.findMany({
      where: {
        OR: [
          { key: { endsWith: ':securityAuditScheduleEnabled' }, value: 'true' },
          { key: 'securityAuditScheduleEnabled', value: 'true' }
        ]
      },
      select: { key: true, value: true }
    });
    const out: Array<{ sellerId: string; targetUrl: string }> = [];
    const seen = new Set<string>();
    for (const r of rows) {
      const sellerId = sellerIdFromSettingKey(r.key) || '';
      if (!sellerId || seen.has(sellerId)) continue;
      seen.add(sellerId);
      const target =
        (await readSellerSetting(sellerId, 'securityAuditTargetUrl')) ||
        String(process.env.APP_URL || '').trim() ||
        (process.env.HOST_APP ? `https://${String(process.env.HOST_APP).split(',')[0].trim()}` : '');
      out.push({ sellerId, targetUrl: target });
    }
    return out;
  } catch {
    return [];
  }
}

export async function maybeNotifySecurityRegression(opts: {
  sellerId: string | null;
  scanId: string;
  type: string;
  target: string;
  score: number;
  findings: AuditFinding[];
}): Promise<void> {
  try {
    const prev = await (prisma as any).securityScan.findFirst({
      where: {
        sellerId: opts.sellerId,
        type: opts.type,
        target: opts.target,
        id: { not: opts.scanId }
      },
      orderBy: { createdAt: 'desc' },
      select: { score: true, findings: true }
    });
    if (!prev) return;

    const prevScore = Number(prev.score || 0);
    const drop = prevScore - opts.score;
    const prevIds = new Set(
      (Array.isArray(prev.findings) ? prev.findings : [])
        .filter((f: any) => f?.severity === 'critical' || f?.severity === 'high')
        .map((f: any) => String(f.id))
    );
    const newHigh = opts.findings.filter(
      (f) => (f.severity === 'critical' || f.severity === 'high') && !prevIds.has(f.id)
    );

    if (drop < 10 && !newHigh.length) return;

    const title =
      drop >= 10
        ? `Security score dropped ${drop} points`
        : `New high/critical security findings (${newHigh.length})`;
    const body =
      drop >= 10
        ? `${opts.target}: ${prevScore} → ${opts.score}`
        : newHigh
            .slice(0, 3)
            .map((f) => f.title)
            .join('; ');

    // Platform scope (null / legacy sentinel) has no seller inbox — log only.
    if (!opts.sellerId || opts.sellerId === '__platform__') {
      console.info('[securityAudit] platform regression', title, body);
      return;
    }

    await (prisma as any).sellerNotification.create({
      data: {
        sellerId: opts.sellerId,
        type: 'security_audit',
        title,
        body,
        payload: { scanId: opts.scanId, target: opts.target, score: opts.score }
      }
    });
  } catch (err: any) {
    console.warn('[securityAudit] notify failed', err?.message || err);
  }
}

export function startSecurityAuditScheduler() {
  import('node-cron')
    .then(async (mod) => {
      const cron = (mod as any).default || mod;
      if (!cron?.schedule) return;
      const { enqueueSecurityJob } = await import('./securityAuditJobs.js');
      const { PLATFORM_SECURITY_SCOPE } = await import('../modules/platformSecurityAuditController.js');
      cron.schedule(
        '0 3 * * 0',
        () => {
          void (async () => {
            // Platform marketplace admin schedule
            try {
              const en = await (prisma as any).setting.findUnique({
                where: { key: 'platformSecurityAuditScheduleEnabled' }
              });
              if (String(en?.value || '') === 'true') {
                const urlRow = await (prisma as any).setting.findUnique({
                  where: { key: 'platformSecurityAuditTargetUrl' }
                });
                const targetUrl =
                  String(urlRow?.value || '').trim() ||
                  String(process.env.APP_URL || '').trim() ||
                  (process.env.HOST_APP
                    ? `https://${String(process.env.HOST_APP).split(',')[0].trim()}`
                    : '');
                enqueueSecurityJob({
                  sellerId: PLATFORM_SECURITY_SCOPE,
                  kind: 'self',
                  target: 'lani-center-self',
                  staffId: null
                });
                if (targetUrl && /^https:\/\//i.test(targetUrl)) {
                  enqueueSecurityJob({
                    sellerId: PLATFORM_SECURITY_SCOPE,
                    kind: 'url',
                    target: targetUrl,
                    staffId: null
                  });
                }
              }
            } catch (err: any) {
              console.warn('[securityAudit] platform schedule failed', err?.message || err);
            }

            const sellers = await listScheduledSellers();
            for (const s of sellers) {
              try {
                enqueueSecurityJob({
                  sellerId: s.sellerId,
                  kind: 'self',
                  target: 'lani-center-self',
                  staffId: null
                });
                if (s.targetUrl && /^https:\/\//i.test(s.targetUrl)) {
                  enqueueSecurityJob({
                    sellerId: s.sellerId,
                    kind: 'url',
                    target: s.targetUrl,
                    staffId: null
                  });
                }
              } catch (err: any) {
                console.warn('[securityAudit] schedule enqueue failed', err?.message || err);
              }
            }
          })();
        },
        { timezone: 'Asia/Baghdad' }
      );
      console.log('[securityAudit] weekly scheduler armed (Sun 03:00 Asia/Baghdad)');
    })
    .catch((err) => {
      console.warn('[securityAudit] node-cron unavailable', err?.message || err);
    });

  try {
    fs.mkdirSync(path.join(__dirname, '../../.cache'), { recursive: true });
  } catch {
    /* ignore */
  }
}
