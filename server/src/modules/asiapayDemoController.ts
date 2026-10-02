// File: server/src/modules/asiapayDemoController.ts
import type { Request, Response } from 'express';
import { prisma } from '../db.js';

/** Live AsiaPay browser redirect (non-demo hosted form). */
export class AsiaPayDemoController {
  static async returnPage(req: Request, res: Response) {
    const orderId = String(req.query.orderId || '').trim();
    const ok = orderId
      ? (await (prisma as any).order.findUnique({ where: { id: orderId } }))
          ?.paymentStatus === 'PAID'
      : false;
    const title = ok ? 'Payment received' : 'Returning to app';
    const body = ok
      ? 'You can return to the Lani Center app.'
      : 'Return to the Lani Center app — we will update your order status.';
    res
      .status(200)
      .type('html')
      .send(`<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title>
<style>html,body{margin:0;background:#f8fafc;font-family:system-ui,sans-serif;color:#0f172a}
main{max-width:28rem;margin:0 auto;padding:2.5rem 1.25rem;text-align:center}
h1{font-size:1.2rem;margin:0 0 .75rem}p{color:#475569;line-height:1.5;margin:0}</style></head>
<body><main><h1>${title}</h1><p>${body}</p></main>
<script>try{document.title=${JSON.stringify(ok ? 'lani-pay-ok' : 'lani-pay-return')}}catch(e){}</script>
</body></html>`);
  }
}
