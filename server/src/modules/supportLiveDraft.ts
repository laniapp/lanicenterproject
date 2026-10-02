/**
 * Sobot-style live draft bridge — agents see what the shopper is typing
 * before Send. Chatwoot only emits typing status; we store draft text here
 * and push updates over SSE so the desk updates without refresh.
 */
import type { Request, Response } from 'express';
import { EventEmitter } from 'events';
import rateLimit from 'express-rate-limit';
import { clientIp } from '../utils/ipLookup.js';
import { prisma } from '../db.js';

const TTL_MS = 45_000;
const MAX_TEXT = 4000;
const MAX_KEYS = 5000;

type DraftEntry = {
  text: string;
  displayName: string;
  buyerId: string;
  phone: string;
  updatedAt: number;
};

type DraftEvent = {
  active: boolean;
  text: string;
  displayName: string;
  buyerId: string;
  phone: string;
  updatedAt: number | null;
  keys: string[];
};

const drafts = new Map<string, DraftEntry>();
const bus = new EventEmitter();
bus.setMaxListeners(250);

function prune() {
  const now = Date.now();
  for (const [k, v] of drafts) {
    if (now - v.updatedAt > TTL_MS) drafts.delete(k);
  }
  if (drafts.size > MAX_KEYS) {
    const oldest = [...drafts.entries()]
      .sort((a, b) => a[1].updatedAt - b[1].updatedAt)
      .slice(0, drafts.size - MAX_KEYS);
    for (const [k] of oldest) drafts.delete(k);
  }
}

function sanitizeKey(raw: unknown): string {
  return String(raw || '')
    .trim()
    .slice(0, 128)
    .replace(/[^\w:@.+-]/g, '');
}

function aliasKeys(opts: {
  key: string;
  buyerId?: string;
  phone?: string;
  contactId?: string;
}): string[] {
  const out: string[] = [];
  const add = (k: string) => {
    const s = sanitizeKey(k);
    if (s && s.length >= 3 && !out.includes(s)) out.push(s);
  };
  add(opts.key);
  if (opts.buyerId) {
    add(opts.buyerId);
    add(`buyer:${opts.buyerId}`);
  }
  if (opts.phone && opts.phone.length >= 8) {
    add(opts.phone);
    add(`phone:${opts.phone}`);
  }
  if (opts.contactId) {
    add(opts.contactId);
    add(`contact:${opts.contactId}`);
  }
  return out;
}

function publish(ev: DraftEvent) {
  bus.emit('draft', ev);
}

function storeAliases(keys: string[], stamp: DraftEntry) {
  for (const k of keys) drafts.set(k, { ...stamp });
}

function deleteAliases(keys: string[]) {
  for (const k of keys) drafts.delete(k);
}

/** Buyer posts ~10/s while typing — keep headroom. */
export const liveDraftPostLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 900,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => clientIp(req) || req.ip || 'unknown',
  validate: false,
  message: { error: 'Too many draft updates.', errorKey: 'err_rate_draft' }
});

/** Poll fallback / list — agents may hit often before SSE connects. */
export const liveDraftReadLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 600,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => clientIp(req) || req.ip || 'unknown',
  validate: false,
  message: { error: 'Too many draft reads.', errorKey: 'err_rate_draft' }
});

/** @deprecated use liveDraftPostLimiter / liveDraftReadLimiter */
export const liveDraftLimiter = liveDraftPostLimiter;

/** POST /api/support/live-draft — buyer posts composer text. */
export async function postLiveDraft(req: Request, res: Response) {
  try {
    prune();
    const key =
      sanitizeKey(req.body?.key) ||
      sanitizeKey(req.body?.buyerId) ||
      sanitizeKey(req.body?.contactId);
    if (!key || key.length < 4) {
      return res.status(400).json({ error: 'key required', errorKey: 'required' });
    }
    const text = String(req.body?.text ?? '').slice(0, MAX_TEXT);
    const displayName = String(req.body?.displayName || '').trim().slice(0, 120);
    const buyerId = String(req.body?.buyerId || '').trim().slice(0, 64);
    const phone = String(req.body?.phone || '').trim().slice(0, 32);
    const contactId = String(req.body?.contactId || '').trim().slice(0, 64);
    const keys = aliasKeys({ key, buyerId, phone, contactId });

    if (!text.trim()) {
      deleteAliases(keys);
      publish({
        active: false,
        text: '',
        displayName,
        buyerId,
        phone,
        updatedAt: null,
        keys
      });
      return res.json({ status: 'ok', cleared: true });
    }

    const stamp: DraftEntry = {
      text,
      displayName,
      buyerId,
      phone,
      updatedAt: Date.now()
    };
    storeAliases(keys, stamp);
    publish({
      active: true,
      text,
      displayName,
      buyerId,
      phone,
      updatedAt: stamp.updatedAt,
      keys
    });
    res.json({ status: 'ok', key, len: text.length });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'draft failed' });
  }
}

/** DELETE /api/support/live-draft — clear after send. */
export async function clearLiveDraft(req: Request, res: Response) {
  try {
    const key =
      sanitizeKey(req.body?.key) ||
      sanitizeKey(req.query?.key) ||
      sanitizeKey(req.body?.buyerId);
    const buyerId = String(req.body?.buyerId || '').trim();
    const phone = String(req.body?.phone || '').trim();
    const contactId = String(req.body?.contactId || '').trim();
    const keys = aliasKeys({ key: key || buyerId || contactId || 'x', buyerId, phone, contactId });
    deleteAliases(keys);
    publish({
      active: false,
      text: '',
      displayName: '',
      buyerId,
      phone,
      updatedAt: null,
      keys
    });
    res.json({ status: 'ok', cleared: true });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'clear failed' });
  }
}

/** GET /api/support/live-draft/stream — SSE push to agents (no refresh). */
export function streamLiveDrafts(req: Request, res: Response) {
  res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache, no-transform');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  res.flushHeaders?.();

  const write = (payload: unknown) => {
    try {
      res.write(`data: ${JSON.stringify(payload)}\n\n`);
    } catch {
      /* closed */
    }
  };

  // Snapshot so UI paints immediately without waiting for next keystroke
  prune();
  const now = Date.now();
  const snap = [...drafts.entries()]
    .filter(
      ([k, v]) =>
        !k.startsWith('buyer:') &&
        !k.startsWith('phone:') &&
        !k.startsWith('contact:') &&
        now - v.updatedAt <= TTL_MS
    )
    .slice(0, 20)
    .map(([key, v]) => ({
      active: true,
      text: v.text,
      displayName: v.displayName,
      buyerId: v.buyerId,
      phone: v.phone,
      updatedAt: v.updatedAt,
      keys: aliasKeys({ key, buyerId: v.buyerId, phone: v.phone })
    }));
  write({ type: 'hello', items: snap });

  const onDraft = (ev: DraftEvent) => write({ type: 'draft', ...ev });
  bus.on('draft', onDraft);
  const hb = setInterval(() => {
    try {
      res.write(`:hb ${Date.now()}\n\n`);
    } catch {
      /* closed */
    }
  }, 12000);

  const cleanup = () => {
    clearInterval(hb);
    bus.off('draft', onDraft);
  };
  req.on('close', cleanup);
  req.on('aborted', cleanup);
}

/** GET /api/support/live-draft/:key — agent panel / poll fallback. */
export async function getLiveDraft(req: Request, res: Response) {
  try {
    prune();
    const key = sanitizeKey(req.params.key);
    if (!key) {
      return res.status(400).json({ error: 'key required' });
    }
    const hit =
      drafts.get(key) ||
      drafts.get(`buyer:${key}`) ||
      drafts.get(`phone:${key}`) ||
      drafts.get(`contact:${key}`) ||
      null;
    res.setHeader('Cache-Control', 'no-store');
    if (!hit || Date.now() - hit.updatedAt > TTL_MS) {
      return res.json({
        active: false,
        text: '',
        displayName: '',
        buyerId: '',
        phone: '',
        updatedAt: null
      });
    }
    res.json({
      active: true,
      text: hit.text,
      displayName: hit.displayName,
      buyerId: hit.buyerId,
      phone: hit.phone,
      updatedAt: hit.updatedAt,
      ageMs: Date.now() - hit.updatedAt
    });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'get failed' });
  }
}

/**
 * GET /api/support/visitor-context?buyerId=&phone=&orderId=
 * Dashboard App: orders / membership for the contact.
 */
export async function getVisitorContext(req: Request, res: Response) {
  try {
    const buyerId = String(req.query?.buyerId || '').trim();
    const phone = String(req.query?.phone || '').trim();
    const orderId = String(req.query?.orderId || '').trim();
    let buyer: any = null;
    if (buyerId) {
      buyer = await (prisma as any).buyer.findUnique({
        where: { id: buyerId },
        select: { id: true, name: true, phone: true, email: true, isActive: true }
      });
    }
    if (!buyer && phone) {
      buyer = await (prisma as any).buyer.findFirst({
        where: { OR: [{ phone }, { phone: { contains: phone.slice(-10) } }] },
        select: { id: true, name: true, phone: true, email: true, isActive: true }
      });
    }
    if (!buyer && orderId) {
      const ord = await (prisma as any).order.findUnique({
        where: { id: orderId },
        select: { buyerId: true }
      });
      if (ord?.buyerId) {
        buyer = await (prisma as any).buyer.findUnique({
          where: { id: ord.buyerId },
          select: { id: true, name: true, phone: true, email: true, isActive: true }
        });
      }
    }
    if (!buyer) {
      return res.json({
        found: false,
        buyer: null,
        orderCount: 0,
        lastOrder: null,
        focusOrder: null,
        plusActive: false
      });
    }
    const orderCount = await (prisma as any).order.count({
      where: { buyerId: buyer.id }
    });
    const orderSelect = {
      id: true,
      status: true,
      codAmountIqd: true,
      totalUsd: true,
      vip: true,
      createdAt: true
    };
    let focusOrder: any = null;
    if (orderId) {
      focusOrder = await (prisma as any).order.findFirst({
        where: { id: orderId, buyerId: buyer.id },
        select: orderSelect
      });
    }
    const lastOrder = await (prisma as any).order.findFirst({
      where: { buyerId: buyer.id },
      orderBy: { createdAt: 'desc' },
      select: orderSelect
    });
    const now = new Date();
    const plus = await (prisma as any).buyerMembership.findFirst({
      where: {
        buyerId: buyer.id,
        isActive: true,
        plan: 'PLUS',
        endsAt: { gt: now }
      },
      select: { endsAt: true }
    });
    const mapOrder = (o: any) =>
      o
        ? {
            id: o.id,
            status: o.status,
            totalIqd: Number(o.codAmountIqd ?? 0),
            totalUsd: Number(o.totalUsd ?? 0),
            createdAt: o.createdAt
          }
        : null;
    res.setHeader('Cache-Control', 'no-store');
    res.json({
      found: true,
      buyer: {
        ...buyer,
        vip: Boolean(lastOrder?.vip)
      },
      orderCount,
      lastOrder: mapOrder(lastOrder),
      focusOrder: mapOrder(focusOrder),
      plusActive: Boolean(plus),
      plusEndsAt: plus?.endsAt || null
    });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'context failed' });
  }
}

/** List recent active drafts (agent overview). */
export async function listLiveDrafts(_req: Request, res: Response) {
  prune();
  const now = Date.now();
  const items = [...drafts.entries()]
    .filter(
      ([k, v]) =>
        !k.startsWith('buyer:') &&
        !k.startsWith('phone:') &&
        !k.startsWith('contact:') &&
        now - v.updatedAt <= TTL_MS
    )
    .map(([key, v]) => ({
      key,
      text: v.text,
      displayName: v.displayName,
      buyerId: v.buyerId,
      phone: v.phone,
      updatedAt: v.updatedAt,
      ageMs: now - v.updatedAt
    }))
    .sort((a, b) => b.updatedAt - a.updatedAt)
    .slice(0, 40);
  res.setHeader('Cache-Control', 'no-store');
  res.json({ items });
}
