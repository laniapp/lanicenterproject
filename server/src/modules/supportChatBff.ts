/**
 * Buyer-facing support chat BFF → Chatwoot widget APIs (native Flutter client).
 */
import type { Request, Response } from 'express';
import multer from 'multer';
import { ENV } from '../config/env.js';

const WEBSITE_TOKEN = String(process.env.SUPPORT_CHAT_WEBSITE_TOKEN || '').trim();

export const supportChatUpload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 12 * 1024 * 1024, files: 1 }
});

function upstreamBase(): string {
  return String(ENV.SUPPORT_CHAT_UPSTREAM || 'http://127.0.0.1:3020').replace(/\/$/, '');
}

function publicSupportHost(): string {
  return String(ENV.SUPPORT_CHAT_PUBLIC_HOST || 'support.lanicenter.com')
    .split(',')[0]
    .trim()
    .replace(/^https?:\/\//, '')
    .replace(/\/$/, '') || 'support.lanicenter.com';
}

function cableUrl(): string {
  const host = publicSupportHost();
  return `wss://${host}/cable`;
}

function customAttrs(body: any): Record<string, string> | undefined {
  const buyerId = String(body?.buyerId || '').trim();
  const orderId = String(body?.orderId || '').trim();
  const source = String(body?.source || '').trim() || 'lanicenter_app';
  if (!buyerId && !orderId) {
    return source !== 'lanicenter_app' ? { source } : undefined;
  }
  const attrs: Record<string, string> = { source };
  if (buyerId) attrs.buyer_id = buyerId;
  if (orderId) attrs.order_id = orderId;
  return attrs;
}

async function cw(
  path: string,
  opts: {
    method?: string;
    authToken?: string;
    body?: unknown;
    query?: Record<string, string>;
    form?: FormData;
  } = {}
) {
  if (!WEBSITE_TOKEN) {
    return { status: 503, json: { error: 'support_unavailable' } };
  }
  const q = new URLSearchParams({
    website_token: WEBSITE_TOKEN,
    ...(opts.query || {})
  });
  const url = `${upstreamBase()}${path}?${q.toString()}`;
  const headers: Record<string, string> = {
    Accept: 'application/json'
  };
  if (opts.authToken) headers['X-Auth-Token'] = opts.authToken;
  let body: BodyInit | undefined;
  if (opts.form) {
    body = opts.form as any;
  } else if (opts.body !== undefined) {
    headers['Content-Type'] = 'application/json';
    body = JSON.stringify(opts.body);
  }
  const res = await fetch(url, {
    method: opts.method || 'GET',
    headers,
    body,
    signal: AbortSignal.timeout(8000)
  });
  const text = await res.text();
  let json: any = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = { raw: text };
  }
  return { status: res.status, json };
}

/** POST /api/support/chat/session — bootstrap widget auth + optional identify. */
export async function chatSession(req: Request, res: Response) {
  try {
    let boot = await cw('/api/v1/widget/config', { method: 'POST', body: {} });
    if (boot.status >= 400 || !boot.json?.website_channel_config?.auth_token) {
      boot = await cw('/api/v1/widget/config', { method: 'POST', body: {} });
    }
    if (boot.status >= 400 || !boot.json?.website_channel_config?.auth_token) {
      return res.status(503).json({
        error: 'support_unavailable',
        message: 'Live support is temporarily unavailable'
      });
    }
    const authToken = boot.json?.website_channel_config?.auth_token as string;
    const buyerId = String(req.body?.buyerId || '').trim();
    const name = String(req.body?.name || '').trim();
    const phone = String(req.body?.phone || '').trim();
    const email = String(req.body?.email || '').trim();
    const attrs = customAttrs(req.body);

    // Naming the contact must not block or fail the chat session.
    if (authToken && (buyerId || name || phone || attrs)) {
      void cw('/api/v1/widget/contact/set_user', {
        method: 'PATCH',
        authToken,
        body: {
          identifier: buyerId || undefined,
          name: name || undefined,
          phone_number: phone || undefined,
          email: email || undefined,
          custom_attributes: attrs
        }
      }).catch(() => undefined);
    }

    const contact = boot.json?.contact || {};
    const cfg = boot.json?.website_channel_config || {};
    res.json({
      authToken,
      pubsubToken: contact.pubsub_token || null,
      contactId: contact.id || null,
      welcomeTitle: cfg.welcome_title || 'Lani Center Support',
      welcomeTagline: cfg.welcome_tagline || '',
      widgetColor: cfg.widget_color || '#2563EB',
      csatEnabled: Boolean(cfg.csat_survey_enabled),
      workingHoursEnabled: Boolean(cfg.working_hours_enabled),
      outOfOfficeMessage: cfg.out_of_office_message || '',
      websiteName: cfg.website_name || 'Lani Center',
      cableUrl: cableUrl()
    });
  } catch (err: any) {
    // Upstream Chatwoot down / DNS — never leak Node "fetch failed" to apps.
    res.status(503).json({
      error: 'support_unavailable',
      message: 'Live support is temporarily unavailable'
    });
  }
}

/** GET /api/support/chat/messages */
export async function chatListMessages(req: Request, res: Response) {
  try {
    const authToken = String(req.headers['x-support-token'] || req.query.authToken || '').trim();
    if (!authToken) return res.status(401).json({ error: 'authToken required' });
    const out = await cw('/api/v1/widget/messages', { authToken });
    res.status(out.status).json(out.json);
  } catch {
    res.status(503).json({ error: 'support_unavailable' });
  }
}

/** POST /api/support/chat/messages { content } or multipart file */
export async function chatSendMessage(req: Request, res: Response) {
  try {
    const authToken = String(req.headers['x-support-token'] || '').trim();
    if (!authToken) return res.status(401).json({ error: 'authToken required' });

    const file = (req as any).file as Express.Multer.File | undefined;
    if (file?.buffer?.length) {
      // Chatwoot widget expects nested Rails params (see sendAttachment in endPoints.js).
      const form = new FormData();
      const content = String(req.body?.content || '').trim();
      if (content) form.append('message[content]', content);
      form.append('message[timestamp]', new Date().toISOString());
      const bytes = new Uint8Array(file.buffer);
      const blob = new Blob([bytes], {
        type: file.mimetype || 'application/octet-stream'
      });
      const filename = file.originalname || 'upload.bin';
      form.append('message[attachments][]', blob, filename);
      const out = await cw('/api/v1/widget/messages', {
        method: 'POST',
        authToken,
        form
      });
      return res.status(out.status).json(out.json);
    }

    const content = String(req.body?.content || '').trim();
    if (!content) return res.status(400).json({ error: 'content required' });
    const out = await cw('/api/v1/widget/messages', {
      method: 'POST',
      authToken,
      body: {
        message: {
          content,
          timestamp: new Date().toISOString()
        }
      }
    });
    res.status(out.status).json(out.json);
  } catch {
    res.status(503).json({ error: 'support_unavailable' });
  }
}

/** PATCH /api/support/chat/messages/:id/csat { rating, feedback? } */
export async function chatSubmitCsat(req: Request, res: Response) {
  try {
    const authToken = String(req.headers['x-support-token'] || '').trim();
    if (!authToken) return res.status(401).json({ error: 'authToken required' });
    const messageId = String(req.params.id || '').trim();
    if (!messageId) return res.status(400).json({ error: 'message id required' });
    const rating = Number(req.body?.rating);
    if (!Number.isFinite(rating) || rating < 1 || rating > 5) {
      return res.status(400).json({ error: 'rating must be 1-5' });
    }
    const feedback = String(req.body?.feedback || '').trim();
    const out = await cw(`/api/v1/widget/messages/${encodeURIComponent(messageId)}`, {
      method: 'PATCH',
      authToken,
      body: {
        message: {
          submitted_values: {
            csat_survey_response: {
              rating: Math.round(rating),
              ...(feedback ? { feedback } : {})
            }
          }
        }
      }
    });
    res.status(out.status).json(out.json || { status: 'ok' });
  } catch {
    res.status(503).json({ error: 'support_unavailable' });
  }
}

/** POST /api/support/chat/typing { typing: boolean } */
export async function chatToggleTyping(req: Request, res: Response) {
  try {
    const authToken = String(req.headers['x-support-token'] || '').trim();
    if (!authToken) return res.status(401).json({ error: 'authToken required' });
    const on = Boolean(req.body?.typing);
    const out = await cw('/api/v1/widget/conversations/toggle_typing', {
      method: 'POST',
      authToken,
      body: { typing_status: on ? 'on' : 'off' }
    });
    // No conversation yet is normal. Do not surface that as a failed chat.
    if (out.status === 404) return res.json({ status: 'ok' });
    res.status(out.status).json(out.json || { status: 'ok' });
  } catch {
    res.json({ status: 'ok' });
  }
}

/** PATCH /api/support/chat/identify — update contact */
export async function chatIdentify(req: Request, res: Response) {
  try {
    const authToken = String(req.headers['x-support-token'] || '').trim();
    if (!authToken) return res.status(401).json({ error: 'authToken required' });
    const buyerId = String(req.body?.buyerId || '').trim();
    const out = await cw('/api/v1/widget/contact/set_user', {
      method: 'PATCH',
      authToken,
      body: {
        identifier: buyerId || undefined,
        name: req.body?.name || undefined,
        phone_number: req.body?.phone || undefined,
        email: req.body?.email || undefined,
        custom_attributes: customAttrs(req.body)
      }
    });
    res.status(out.status).json(out.json);
  } catch {
    res.status(503).json({ error: 'support_unavailable' });
  }
}
