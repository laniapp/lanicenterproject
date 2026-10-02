import type { Response } from 'express';

type LiveEvent = {
  type: string;
  sellerId?: string | null;
  payload?: unknown;
};

type Client = { res: Response; sellerId: string };

const clients = new Set<Client>();

export function publishLive(event: LiveEvent) {
  const data = `data: ${JSON.stringify(event)}\n\n`;
  for (const c of clients) {
    if (event.sellerId && c.sellerId && event.sellerId !== c.sellerId) continue;
    try {
      c.res.write(data);
    } catch {
      clients.delete(c);
    }
  }
}

export function subscribeLive(res: Response, sellerId: string) {
  if (res.headersSent) {
    // Caller already committed a non-SSE response — refuse rather than crash.
    try {
      res.end();
    } catch {
      /* ignore */
    }
    return;
  }
  res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache, no-transform');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  try {
    res.flushHeaders?.();
  } catch {
    /* already flushed */
  }
  try {
    res.write(`data: ${JSON.stringify({ type: 'connected', sellerId })}\n\n`);
  } catch {
    return;
  }

  const client: Client = { res, sellerId: String(sellerId || '') };
  clients.add(client);

  const ping = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch {
      clearInterval(ping);
      clients.delete(client);
    }
  }, 25000);

  reqOnClose(res, () => {
    clearInterval(ping);
    clients.delete(client);
  });
}

function reqOnClose(res: Response, fn: () => void) {
  res.on('close', fn);
  res.req?.on('close', fn);
}
