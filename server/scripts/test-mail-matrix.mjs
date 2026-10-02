/**
 * Send branded templates via every mail provider × domain From address.
 * Usage: npx tsx scripts/test-mail-matrix.mjs [to@email]
 */
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env'), override: true });

const TO = process.argv[2] || 'rand.bahadinpsn@gmail.com';
const PROVIDERS = ['brevo', 'resend', 'smtp', 'sendpulse'];
const FROM_ADDRESSES = [
  'noreply@lanicenter.com',
  'contact@lanicenter.com',
];
const CONTACT_LOCALES = ['en', 'ckb', 'ar'];

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const {
  sendOtpEmail,
  sendContactAckEmail,
  isBrevoConfigured,
  isResendConfigured,
  isSmtpConfigured,
  isSendpulseConfigured,
} = await import('../src/services/mailService.ts');

function providerReady(id) {
  switch (id) {
    case 'brevo':
      return isBrevoConfigured();
    case 'resend':
      return isResendConfigured();
    case 'smtp':
      return isSmtpConfigured();
    case 'sendpulse':
      return isSendpulseConfigured();
    default:
      return false;
  }
}

const results = [];

async function runOne(label, fn) {
  const started = Date.now();
  try {
    const r = await fn();
    const row = {
      label,
      ok: true,
      provider: r?.provider,
      id: r?.id || '',
      ms: Date.now() - started,
    };
    results.push(row);
    console.log('OK ', label, '→', r?.provider, r?.id || '-');
  } catch (err) {
    const row = {
      label,
      ok: false,
      error: err?.message || String(err),
      ms: Date.now() - started,
    };
    results.push(row);
    console.error('FAIL', label, '→', row.error);
  }
  await sleep(800);
}

console.log(`Mail matrix → ${TO}`);
console.log('Providers:', PROVIDERS.filter(providerReady).join(', ') || '(none configured)');
console.log('From:', FROM_ADDRESSES.join(', '));
console.log('---');

for (const provider of PROVIDERS) {
  if (!providerReady(provider)) {
    console.log('SKIP provider (not configured):', provider);
    results.push({ label: `provider:${provider}`, ok: false, error: 'not configured' });
    continue;
  }

  for (const from of FROM_ADDRESSES) {
    process.env.MAIL_PROVIDER = provider;
    process.env.MAIL_FROM = from;

    const code = String(100000 + Math.floor(Math.random() * 900000));
    await runOne(`${provider} | ${from} | otp-2fa`, () =>
      sendOtpEmail({
        to: TO,
        code,
        userName: 'Rand',
        expiresMinutes: 10,
      })
    );

    for (const locale of CONTACT_LOCALES) {
      await runOne(`${provider} | ${from} | contact-ack:${locale}`, () =>
        sendContactAckEmail({
          to: TO,
          userName: 'Rand',
          locale,
        })
      );
    }
  }
}

const ok = results.filter((r) => r.ok).length;
const fail = results.length - ok;
console.log('---');
console.log(`Done: ${ok} sent, ${fail} failed, ${results.length} total`);
console.log(JSON.stringify(results, null, 2));
process.exit(fail && ok === 0 ? 1 : 0);
