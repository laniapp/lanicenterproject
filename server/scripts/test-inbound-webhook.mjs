/**
 * Self-test inbound webhook → local lani-mail INBOX.
 * Usage: npx tsx scripts/test-inbound-webhook.mjs [to@lanicenter.com]
 */
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env'), override: true });

const to = process.argv[2] || 'contact@lanicenter.com';
const secret = String(process.env.INBOUND_MAIL_WEBHOOK_SECRET || '').trim();
const base = String(process.env.API_PUBLIC_URL || process.env.APP_URL || 'http://127.0.0.1:3010')
  .trim()
  .replace(/\/$/, '');

if (!secret) {
  console.error('INBOUND_MAIL_WEBHOOK_SECRET missing in server/.env');
  process.exit(1);
}

const stamp = new Date().toISOString();
const raw = [
  `From: inbound-test@lanicenter.com`,
  `To: ${to}`,
  `Subject: [Lani inbound self-test] ${stamp}`,
  `MIME-Version: 1.0`,
  `Content-Type: text/plain; charset=utf-8`,
  ``,
  `Inbound webhook self-test at ${stamp}.`,
  `If you see this in webmail Shared/INBOX, Cloudflare Worker → API → lani-mail is OK.`,
  ``,
].join('\r\n');

const url = `${base}/api/webhooks/inbound-email`;
const res = await fetch(url, {
  method: 'POST',
  headers: {
    'content-type': 'application/json',
    'x-lani-mail-secret': secret,
  },
  body: JSON.stringify({
    rawBase64: Buffer.from(raw, 'utf8').toString('base64'),
    from: 'inbound-test@lanicenter.com',
    to,
    subject: `[Lani inbound self-test] ${stamp}`,
  }),
});

const body = await res.text();
console.log('POST', url, '→', res.status);
console.log(body);
if (!res.ok) process.exit(1);
console.log('Check https://mail.lanicenter.com (contact@) for the test message.');
