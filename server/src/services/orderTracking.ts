// File: server/src/services/orderTracking.ts
export type StatusEvent = {
  status: string;
  at: string;
  note?: string | null;
  by?: string | null;
};

export function appendTimeline(
  meta: any,
  status: string,
  opts?: { note?: string | null; by?: string | null; trackingCode?: string | null }
) {
  const base = meta && typeof meta === 'object' ? { ...meta } : {};
  const timeline: StatusEvent[] = Array.isArray(base.timeline) ? [...base.timeline] : [];
  const st = String(status || '').toUpperCase();
  const last = timeline[timeline.length - 1];
  if (!last || String(last.status).toUpperCase() !== st) {
    timeline.push({
      status: st,
      at: new Date().toISOString(),
      note: opts?.note ? String(opts.note).slice(0, 240) : null,
      by: opts?.by || null
    });
  }
  base.timeline = timeline;
  if (opts?.trackingCode != null) {
    const code = String(opts.trackingCode).trim().slice(0, 80);
    if (code) base.trackingCode = code;
  }
  return base;
}

export function seedTimeline(meta: any, status: string, at?: Date | string) {
  const base = meta && typeof meta === 'object' ? { ...meta } : {};
  if (Array.isArray(base.timeline) && base.timeline.length) return base;
  base.timeline = [
    {
      status: String(status || 'PENDING').toUpperCase(),
      at: at ? new Date(at).toISOString() : new Date().toISOString(),
      note: null,
      by: 'system'
    }
  ];
  return base;
}

export function publicTracking(order: any) {
  const meta = (order?.paymentMeta as any) || {};
  let timeline: StatusEvent[] = Array.isArray(meta.timeline) ? meta.timeline : [];
  if (!timeline.length) {
    timeline = [
      {
        status: String(order.status || 'PENDING').toUpperCase(),
        at: new Date(order.createdAt || Date.now()).toISOString(),
        note: null,
        by: 'system'
      }
    ];
  }
  const current = String(order.status || '').toUpperCase();
  const pipeline =
    current === 'AWAITING_PAYMENT' ||
    (current === 'FAILED' && String(order.paymentMethod || '') !== 'COD')
      ? ['AWAITING_PAYMENT', 'PROCESSING', 'DISPATCHED', 'DELIVERED']
      : current === 'PENDING' || current === 'FAILED'
        ? ['PENDING', 'PROCESSING', 'DISPATCHED', 'DELIVERED']
        : ['PROCESSING', 'DISPATCHED', 'DELIVERED'];

  return {
    currentStatus: current,
    trackingCode: meta.trackingCode || null,
    timeline,
    pipeline
  };
}

export const ALLOWED_SELLER_STATUSES = new Set([
  'PENDING',
  'AWAITING_PAYMENT',
  'PROCESSING',
  'DISPATCHED',
  'DELIVERED',
  'RETURNED',
  'FAILED'
]);
