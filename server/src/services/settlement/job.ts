import { prisma } from '../../db.js';
import { releaseSettlement } from './release.js';
import { recordSettlementJob } from '../../modules/platformShared.js';

/**
 * Release settlements that are due (releasableAt <= now) for SCHEDULED / BOTH modes.
 * Also promotes HELD → RELEASABLE when releasableAt passed.
 */
export async function runSettlementJob() {
  const now = new Date();
  const due = await (prisma as any).orderSettlement.findMany({
    where: {
      status: { in: ['HELD', 'RELEASABLE'] },
      releasableAt: { lte: now },
      NOT: { status: { in: ['RELEASED', 'REFUNDED', 'CANCELLED'] } }
    },
    take: 200,
    orderBy: { releasableAt: 'asc' }
  });

  let released = 0;
  let errors = 0;
  for (const row of due) {
    try {
      const seller = await prisma.seller.findUnique({
        where: { id: row.sellerId },
        select: { settlementMode: true } as any
      });
      const mode = String((seller as any)?.settlementMode || 'ON_DELIVERED').toUpperCase();
      if (mode === 'ON_DELIVERED' && row.status === 'HELD' && !row.releasedAt) {
        if (row.status !== 'RELEASABLE') continue;
      }
      if (mode === 'ON_DELIVERED' && row.status === 'HELD') continue;

      if (row.status === 'HELD') {
        await (prisma as any).orderSettlement.update({
          where: { id: row.id },
          data: { status: 'RELEASABLE' }
        });
      }
      const result = await releaseSettlement(row.orderId);
      if (result.ok && !(result as any).already) released += 1;
    } catch (err) {
      errors += 1;
      console.warn('[settlementJob] release failed', row.orderId, (err as any)?.message || err);
    }
  }
  const out = { scanned: due.length, released, errors };
  recordSettlementJob(out);
  return out;
}

export function startSettlementSchedule() {
  import('node-cron')
    .then((cron) => {
      cron.schedule('*/15 * * * *', () => {
        void runSettlementJob().then((r) => {
          if (r.scanned > 0) {
            console.log('[settlementJob]', r);
          }
        });
      });
      console.log('[settlementJob] scheduled */15 * * * *');
    })
    .catch((err) => {
      console.warn('[settlementJob] node-cron unavailable', err?.message || err);
    });
}
