import { prisma } from '../../db.js';
import { getDropshipAdapter } from './adapters.js';
import { parseDropshipStore } from './types.js';

/** After Lani payment succeeds, enqueue one job per dropship line. Idempotent. */
export async function enqueueDropshipJobsForOrder(orderId: string): Promise<number> {
  const order = await (prisma as any).order.findUnique({
    where: { id: orderId },
    include: {
      lines: {
        include: {
          product: {
            select: {
              id: true,
              sellerId: true,
              fulfillmentMode: true,
              sourceStore: true,
              sourceUrl: true,
              sourceExternalId: true,
              dropshipStatus: true
            }
          }
        }
      }
    }
  });
  if (!order) return 0;

  let created = 0;
  for (const line of order.lines || []) {
    const p = line.product;
    if (!p || String(p.fulfillmentMode || '').toUpperCase() !== 'DROPSHIP') continue;
    if (String(p.dropshipStatus || '').toUpperCase() === 'PAUSED') continue;
    const store = parseDropshipStore(p.sourceStore) || 'OTHER';

    const existing = await (prisma as any).dropshipFulfillment.findFirst({
      where: {
        orderId,
        orderItemId: line.id,
        status: { notIn: ['CANCELLED'] }
      }
    });
    if (existing) continue;

    await (prisma as any).dropshipFulfillment.create({
      data: {
        orderId,
        orderItemId: line.id,
        productId: p.id,
        sellerId: p.sellerId || order.sellerId || null,
        sourceStore: store,
        sourceExternalId: p.sourceExternalId || null,
        sourceUrl: p.sourceUrl || null,
        quantity: Math.max(1, Number(line.quantity) || 1),
        status: 'QUEUED'
      }
    });
    created++;
  }
  if (created) {
    console.info('[dropship] enqueued', { orderId, created });
    // Fully automatic: process immediately, cron remains as backup.
    void processDropshipQueue(Math.max(10, created)).catch((err) =>
      console.warn('[dropship] immediate process failed', err?.message || err)
    );
  }
  return created;
}

async function processOneJob(job: any): Promise<void> {
  const adapter = getDropshipAdapter(job.sourceStore);
  const order = await (prisma as any).order.findUnique({ where: { id: job.orderId } });
  if (!order) {
    await (prisma as any).dropshipFulfillment.update({
      where: { id: job.id },
      data: { status: 'FAILED', lastError: 'order_missing', attempts: (job.attempts || 0) + 1 }
    });
    return;
  }

  if (job.status === 'QUEUED' || job.status === 'FAILED') {
    await (prisma as any).dropshipFulfillment.update({
      where: { id: job.id },
      data: { status: 'SUBMITTING', attempts: (job.attempts || 0) + 1, lastError: null }
    });
    try {
      const result = await adapter.purchase({
        jobId: job.id,
        sourceStore: parseDropshipStore(job.sourceStore) || 'OTHER',
        sourceExternalId: job.sourceExternalId,
        sourceUrl: job.sourceUrl,
        quantity: job.quantity || 1,
        shipTo: {
          name: order.customerName,
          phone: order.phone,
          governorate: order.governorate,
          district: order.district,
          landmark: order.landmark
        }
      });
      await (prisma as any).dropshipFulfillment.update({
        where: { id: job.id },
        data: {
          status: 'PURCHASED',
          externalOrderId: result.externalOrderId,
          purchasedAt: new Date(),
          lastError: null
        }
      });
    } catch (err: any) {
      const msg = String(err?.message || err).slice(0, 500);
      await (prisma as any).dropshipFulfillment.update({
        where: { id: job.id },
        data: { status: 'FAILED', lastError: msg }
      });
    }
    return;
  }

  if (job.status === 'PURCHASED' && job.externalOrderId) {
    try {
      const tr = await adapter.fetchTracking(job.externalOrderId);
      if (tr.status === 'SHIPPED') {
        await (prisma as any).dropshipFulfillment.update({
          where: { id: job.id },
          data: {
            status: 'SHIPPED',
            trackingNumber: tr.trackingNumber || null,
            trackingUrl: tr.trackingUrl || null,
            shippedAt: new Date()
          }
        });
        try {
          await (prisma as any).order.update({
            where: { id: job.orderId },
            data: { status: 'DISPATCHED' }
          });
        } catch (err: any) {
          console.warn('[dropship] order status update failed', err?.message || err);
        }
      }
    } catch (err: any) {
      console.warn('[dropship] tracking failed', job.id, err?.message || err);
    }
  }
}

/** Process a batch of queued / purchased jobs. */
export async function processDropshipQueue(limit = 20): Promise<number> {
  const jobs = await (prisma as any).dropshipFulfillment.findMany({
    where: {
      OR: [
        { status: 'QUEUED' },
        { status: 'FAILED', attempts: { lt: 5 } },
        { status: 'PURCHASED' }
      ]
    },
    orderBy: { createdAt: 'asc' },
    take: limit
  });
  for (const job of jobs) {
    try {
      await processOneJob(job);
    } catch (err: any) {
      console.warn('[dropship] job error', job.id, err?.message || err);
    }
  }
  return jobs.length;
}

let started = false;
export function startDropshipSchedule(): void {
  if (started) return;
  started = true;
  import('node-cron')
    .then((cron) => {
      cron.schedule('*/2 * * * *', () => {
        void processDropshipQueue().catch((err) =>
          console.warn('[dropship] tick failed', err?.message || err)
        );
      });
      console.info('[dropship] schedule started (every 2 min)');
    })
    .catch((err) => console.warn('[dropship] node-cron unavailable', err?.message || err));
}
