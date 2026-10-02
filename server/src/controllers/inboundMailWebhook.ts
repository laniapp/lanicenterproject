/**
 * Deliver inbound contact@ mail from Cloudflare Email Worker into local lani-mail.
 */
import { spawn } from 'child_process';
import type { Request, Response } from 'express';

const CONTAINER = String(process.env.MAIL_CONTAINER || 'lani-mail').trim();

function webhookSecret() {
  return String(process.env.INBOUND_MAIL_WEBHOOK_SECRET || '').trim();
}

function authorize(req: Request): boolean {
  const expected = webhookSecret();
  if (!expected) return false;
  const got = String(req.headers['x-lani-mail-secret'] || '').trim();
  return got.length > 0 && got === expected;
}

function deliverRawMime(raw: Buffer, envelopeTo: string, envelopeFrom: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const to = envelopeTo || 'contact@lanicenter.com';
    const from = envelopeFrom || 'unknown@invalid';
    const child = spawn(
      'docker',
      ['exec', '-i', CONTAINER, 'sendmail', '-i', '-f', from, '--', to],
      { stdio: ['pipe', 'pipe', 'pipe'] }
    );
    let stderr = '';
    child.stderr.on('data', (c) => {
      stderr += String(c);
    });
    child.on('error', reject);
    child.on('close', (code) => {
      if (code === 0) resolve();
      else reject(new Error(`sendmail exit ${code}: ${stderr || 'unknown'}`));
    });
    child.stdin.write(raw);
    child.stdin.end();
  });
}

/** POST /api/webhooks/inbound-email — raw MIME or JSON { rawBase64, from, to, subject } */
export async function inboundEmailWebhook(req: Request, res: Response) {
  if (!authorize(req)) {
    return res.status(401).json({ error: 'unauthorized' });
  }

  try {
    let raw: Buffer;
    let from = String(req.headers['x-mail-from'] || '').trim();
    let to = String(req.headers['x-mail-to'] || '').trim();

    const ct = String(req.headers['content-type'] || '').toLowerCase();
    if (ct.includes('application/json') && req.body && typeof req.body === 'object') {
      const b = req.body as Record<string, unknown>;
      from = String(b.from || from || '').trim();
      to = String(b.to || to || 'contact@lanicenter.com').trim();
      if (typeof b.rawBase64 === 'string' && b.rawBase64) {
        raw = Buffer.from(b.rawBase64, 'base64');
      } else if (typeof b.raw === 'string') {
        raw = Buffer.from(b.raw, 'utf8');
      } else {
        return res.status(400).json({ error: 'missing raw or rawBase64' });
      }
    } else if (Buffer.isBuffer(req.body)) {
      raw = req.body;
    } else if (typeof req.body === 'string') {
      raw = Buffer.from(req.body, 'utf8');
    } else {
      return res.status(400).json({ error: 'expected raw MIME body' });
    }

    if (!raw.length) {
      return res.status(400).json({ error: 'empty body' });
    }
    if (raw.length > 25 * 1024 * 1024) {
      return res.status(413).json({ error: 'too large' });
    }

    await deliverRawMime(raw, to || 'contact@lanicenter.com', from || 'unknown@invalid');
    return res.json({ ok: true, deliveredTo: to || 'contact@lanicenter.com' });
  } catch (err: any) {
    console.error('[inbound-mail]', err?.message || err);
    return res.status(502).json({ error: 'delivery_failed', detail: String(err?.message || err) });
  }
}
