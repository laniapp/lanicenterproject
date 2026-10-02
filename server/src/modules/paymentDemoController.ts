// File: server/src/modules/paymentDemoController.ts
import type { Request, Response } from 'express';
import { markOrderFailedOrExpired, markOrderPaid } from '../services/payments/index.js';
import {
  getDemoPayment,
  setDemoPaymentStatus
} from '../services/payments/demoStore.js';
import {
  normalizeDemoProvider,
  providerDemoEnabled,
  providerDisplayName
} from '../services/payments/demoMode.js';
import type { PaymentMethodId } from '../services/payments/types.js';
import { prisma } from '../db.js';

function demoDisabled(res: Response) {
  return res.status(404).send('Payment demo mode is disabled for this provider.');
}

function demoPageHtml(opts: {
  provider: Exclude<PaymentMethodId, 'COD'>;
  ref: string;
  orderId: string;
  amountIqd: number;
}) {
  const { provider, ref, orderId, amountIqd } = opts;
  const name = providerDisplayName(provider);
  const returnBase = `/api/payments/demo/${provider.toLowerCase()}/${encodeURIComponent(ref)}/return`;
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>Lani — ${name} demo</title>
  <style>
    body { font-family: system-ui, sans-serif; background:#f4f7fb; margin:0; padding:24px; }
    .card { max-width:420px; margin:40px auto; background:#fff; border-radius:16px; padding:24px; box-shadow:0 8px 30px rgba(15,23,42,.08); }
    h1 { font-size:20px; margin:0 0 8px; color:#0f172a; }
    p { color:#64748b; line-height:1.45; font-size:14px; }
    .badge { display:inline-block; background:#eff6ff; color:#2563eb; font-size:12px; font-weight:700; padding:4px 10px; border-radius:999px; margin-bottom:12px; }
    .amt { font-size:28px; font-weight:800; color:#2563eb; margin:16px 0; }
    .row { display:flex; gap:10px; margin-top:20px; }
    a.btn { flex:1; text-align:center; text-decoration:none; padding:14px 12px; border-radius:12px; font-weight:700; }
    .ok { background:#2563eb; color:#fff; }
    .fail { background:#fee2e2; color:#b91c1c; }
    code { font-size:12px; word-break:break-all; }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">DEMO — no real charge</div>
    <h1>${name} checkout</h1>
    <p>Test the full Lani payment flow. Tap a button below — the app will poll and confirm your order.</p>
    <div class="amt">IQD ${amountIqd.toLocaleString('en-IQ')}</div>
    <p>Order <code>${orderId.slice(0, 8).toUpperCase()}</code></p>
    <div class="row">
      <a class="btn ok" href="${returnBase}?result=success">Simulate paid</a>
      <a class="btn fail" href="${returnBase}?result=failed">Simulate failed</a>
    </div>
  </div>
</body>
</html>`;
}

function returnHtml(ok: boolean) {
  const title = ok ? 'Payment received' : 'Returning to app';
  const body = ok
    ? 'You can return to the Lani Center app.'
    : 'Return to the Lani Center app — we will update your order status.';
  return `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title>
<style>html,body{margin:0;background:#f8fafc;font-family:system-ui,sans-serif;color:#0f172a}
main{max-width:28rem;margin:0 auto;padding:2.5rem 1.25rem;text-align:center}
h1{font-size:1.2rem;margin:0 0 .75rem}p{color:#475569;line-height:1.5;margin:0}</style></head>
<body><main><h1>${title}</h1><p>${body}</p></main>
<script>try{document.title=${JSON.stringify(ok ? 'lani-pay-ok' : 'lani-pay-return')}}catch(e){}</script>
</body></html>`;
}

async function findOrderForDemo(row: { orderId: string; ref: string }) {
  return (
    (await (prisma as any).order.findUnique({ where: { id: row.orderId } })) ||
    (await (prisma as any).order.findFirst({
      where: { externalPaymentId: row.ref }
    }))
  );
}

export class PaymentDemoController {
  static demoPage(req: Request, res: Response) {
    const provider = normalizeDemoProvider(String(req.params.provider || ''));
    if (!provider) return res.status(400).send('Unknown payment provider.');
    if (!providerDemoEnabled(provider)) return demoDisabled(res);

    const ref = String(req.params.ref || '').trim();
    const row = getDemoPayment(provider, ref);
    if (!row) return res.status(404).send('Demo payment not found.');

    res.type('html').send(
      demoPageHtml({
        provider,
        ref,
        orderId: row.orderId,
        amountIqd: row.amountIqd
      })
    );
  }

  static async demoReturn(req: Request, res: Response) {
    const provider = normalizeDemoProvider(String(req.params.provider || ''));
    if (!provider) return res.status(400).send('Unknown payment provider.');
    if (!providerDemoEnabled(provider)) return demoDisabled(res);

    const ref = String(req.params.ref || '').trim();
    const result = String(req.query.result || 'success').toLowerCase();
    const row = getDemoPayment(provider, ref);
    if (!row) return res.status(404).send('Demo payment not found.');

    const order = await findOrderForDemo(row);

    if (result === 'success') {
      setDemoPaymentStatus(provider, ref, 'PAID');
      if (order) await markOrderPaid(order.id, row.amountIqd);
      return res.type('html').send(returnHtml(true));
    }

    setDemoPaymentStatus(provider, ref, 'FAILED');
    if (order) await markOrderFailedOrExpired(order.id, 'FAILED');
    return res.type('html').send(returnHtml(false));
  }

  /** Live provider browser return (non-demo hosted forms). */
  static returnPage(_req: Request, res: Response) {
    res.type('html').send(returnHtml(true));
  }
}
