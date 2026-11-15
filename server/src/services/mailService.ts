/**
 * Outbound transactional mail from noreply@lanicenter.com.
 * Primary: homeserver SMTP (lani-mail / Postfix). Optional SaaS providers
 * remain in code for rollback but are not used when MAIL_PROVIDER=smtp.
 * Inbound contact@: Cloudflare Email Routing → Worker → webhook → local mailbox.
 */
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import nodemailer from 'nodemailer';
import { ENV } from '../config/env.js';
import {
  contactCopy,
  EMAIL_LOCALES,
  isRtlLocale,
  normalizeEmailLocale,
  otpCopy,
  type EmailLocale,
} from './emailI18n.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export type MailPayload = {
  to: string;
  subject: string;
  html: string;
  text?: string;
};

export type { EmailLocale };
export { EMAIL_LOCALES, normalizeEmailLocale };

export function mailFromAddress() {
  return String(process.env.MAIL_FROM || 'noreply@lanicenter.com').trim();
}

export function mailFromName() {
  return String(process.env.MAIL_FROM_NAME || ENV.OTP_BRAND_NAME || 'Lani Center').trim();
}

export function supportEmail() {
  return String(process.env.SUPPORT_EMAIL || 'contact@lanicenter.com').trim();
}

export type MailProviderId = 'brevo' | 'sendpulse' | 'resend' | 'smtp';

const DEFAULT_FALLBACK_ORDER: MailProviderId[] = [
  'smtp',
  'brevo',
  'resend',
  'sendpulse',
];

const DEFAULT_DAILY_QUOTAS: Record<MailProviderId, number> = {
  smtp: 10000, // homeserver Postfix — soft local cap only
  brevo: 1000,
  sendpulse: 1000,
  resend: 300,
};

type QuotaFile = { day: string; used: Partial<Record<MailProviderId, number>>; exhausted: Partial<Record<MailProviderId, boolean>> };

function quotaPath() {
  return path.join(process.cwd(), 'data', 'mail-quota.json');
}

function utcDay() {
  return new Date().toISOString().slice(0, 10);
}

function readQuota(): QuotaFile {
  const day = utcDay();
  try {
    const raw = fs.readFileSync(quotaPath(), 'utf8');
    const parsed = JSON.parse(raw) as QuotaFile;
    if (parsed?.day === day && parsed.used && typeof parsed.used === 'object') {
      return {
        day,
        used: parsed.used || {},
        exhausted: parsed.exhausted || {},
      };
    }
  } catch {
    /* fresh day / missing file */
  }
  return { day, used: {}, exhausted: {} };
}

function writeQuota(q: QuotaFile) {
  try {
    const dir = path.dirname(quotaPath());
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(quotaPath(), JSON.stringify(q, null, 2));
  } catch (err) {
    console.warn('[mail] quota persist failed:', (err as Error)?.message || err);
  }
}

function dailyQuota(id: MailProviderId) {
  const envKey = `MAIL_QUOTA_${id.toUpperCase()}`;
  const n = Number(process.env[envKey] || DEFAULT_DAILY_QUOTAS[id]);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : DEFAULT_DAILY_QUOTAS[id];
}

function remainingToday(id: MailProviderId) {
  const q = readQuota();
  if (q.exhausted[id]) return 0;
  const used = Number(q.used[id] || 0);
  return Math.max(0, dailyQuota(id) - used);
}

function recordSend(id: MailProviderId) {
  const q = readQuota();
  q.used[id] = Number(q.used[id] || 0) + 1;
  if (q.used[id]! >= dailyQuota(id)) q.exhausted[id] = true;
  writeQuota(q);
}

function markExhausted(id: MailProviderId, reason: string) {
  const q = readQuota();
  q.exhausted[id] = true;
  writeQuota(q);
  console.warn(`[mail] ${id} marked exhausted for ${q.day}: ${reason}`);
}

function isQuotaOrRateError(status: number, msg: string) {
  if (status === 429) return true;
  const m = msg.toLowerCase();
  return (
    m.includes('rate limit') ||
    m.includes('ratelimit') ||
    m.includes('too many') ||
    m.includes('quota') ||
    m.includes('daily limit') ||
    m.includes('send limit')
  );
}

/** Hourly caps (e.g. SendPulse ~50/h) — skip provider this send, don't burn the day. */
function isHourlyOnlyRateLimit(msg: string) {
  const m = msg.toLowerCase();
  return m.includes('hour') || m.includes('per hour') || m.includes('/hour');
}

export function isSmtpConfigured() {
  return Boolean(
    String(process.env.SMTP_HOST || '').trim() &&
      String(process.env.SMTP_USER || '').trim() &&
      String(process.env.SMTP_PASS || '').trim()
  );
}

export function isBrevoConfigured() {
  return Boolean(String(process.env.BREVO_API_KEY || '').trim());
}

export function isSendpulseConfigured() {
  if (String(process.env.SENDPULSE_API_KEY || '').trim()) return true;
  return Boolean(
    String(process.env.SENDPULSE_API_USER_ID || process.env.SENDPULSE_CLIENT_ID || '').trim() &&
      String(process.env.SENDPULSE_API_SECRET || process.env.SENDPULSE_CLIENT_SECRET || '').trim()
  );
}

export function isResendConfigured() {
  return Boolean(String(process.env.RESEND_API_KEY || '').trim());
}

function isProviderConfigured(id: MailProviderId) {
  switch (id) {
    case 'brevo':
      return isBrevoConfigured();
    case 'sendpulse':
      return isSendpulseConfigured();
    case 'resend':
      return isResendConfigured();
    case 'smtp':
      return isSmtpConfigured();
  }
}

export function isMailConfigured() {
  if (isSmtpConfigured()) return true;
  return DEFAULT_FALLBACK_ORDER.some(isProviderConfigured);
}

function parseFallbackOrder(): MailProviderId[] {
  const raw = String(process.env.MAIL_FALLBACK_ORDER || '').trim();
  const allowed = new Set<string>(DEFAULT_FALLBACK_ORDER);
  if (raw) {
    const list = raw
      .split(/[,\s]+/)
      .map((s) => s.trim().toLowerCase())
      .filter((s): s is MailProviderId => allowed.has(s));
    if (list.length) return list;
  }
  return [...DEFAULT_FALLBACK_ORDER];
}

/** Providers to attempt for this process (env + remaining quota). */
export function configuredProviders(): MailProviderId[] {
  const force = String(process.env.MAIL_PROVIDER || 'auto').trim().toLowerCase();
  if (force && force !== 'auto' && force !== 'fallback' && force !== 'smtp') {
    if ((DEFAULT_FALLBACK_ORDER as string[]).includes(force) && isProviderConfigured(force as MailProviderId)) {
      return [force as MailProviderId];
    }
  }
  // MAIL_PROVIDER=smtp means prefer smtp-only only when explicitly set and no auto
  if (force === 'smtp') {
    return isSmtpConfigured() ? ['smtp'] : parseFallbackOrder().filter(isProviderConfigured);
  }
  return parseFallbackOrder().filter(isProviderConfigured);
}

/** Simple status for ops/debug. */
export function providerStatus() {
  const q = readQuota();
  const providers = DEFAULT_FALLBACK_ORDER.map((id) => ({
    id,
    configured: isProviderConfigured(id),
    dailyQuota: dailyQuota(id),
    usedToday: Number(q.used[id] || 0),
    remainingToday: remainingToday(id),
    exhausted: Boolean(q.exhausted[id]),
  }));
  return {
    mode: String(process.env.MAIL_PROVIDER || 'auto').trim() || 'auto',
    order: parseFallbackOrder(),
    active: configuredProviders(),
    day: q.day,
    configured: isMailConfigured(),
    providers,
    smtp: {
      host: String(process.env.SMTP_HOST || '').trim() || null,
      user: String(process.env.SMTP_USER || '').trim() || null,
    },
  };
}

/** Absolute public origin for email assets (logos). Prefer app host — apex redirects. */
export function emailAssetBase() {
  const explicit = String(process.env.EMAIL_ASSET_BASE || '').trim().replace(/\/$/, '');
  if (explicit) return explicit;
  const appHost = String(process.env.HOST_APP || ENV.HOST_APP || 'lanicenter.com')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');
  if (appHost) return `https://${appHost}`;
  const app = String(process.env.APP_URL || ENV.APP_URL || '')
    .trim()
    .replace(/\/$/, '');
  return app || 'https://lanicenter.com';
}

export function emailLogoUrls() {
  const base = emailAssetBase();
  return {
    favicon: `${base}/email/favicon.png`,
    wordmark: `${base}/email/logo-wordmark.png`,
  };
}

function loadTemplate(fileName: string): string {
  const candidates = [
    path.join(__dirname, '../../email-templates', fileName),
    path.join(process.cwd(), 'email-templates', fileName),
  ];
  for (const p of candidates) {
    try {
      return fs.readFileSync(p, 'utf8');
    } catch {
      /* next */
    }
  }
  return '';
}

function fillTemplate(html: string, params: Record<string, string>) {
  return html.replace(/\{\{\s*params\.([A-Z0-9_]+)\s*\}\}/g, (_, key: string) => {
    return params[key] ?? '';
  });
}

function defaultName(userName?: string) {
  const n = (userName || '').trim();
  return n || 'there';
}

export function buildOtpEmail(opts: {
  to: string;
  code: string;
  userName?: string;
  expiresMinutes?: number;
}) {
  const brand = mailFromName();
  const support = supportEmail();
  const expires = String(opts.expiresMinutes ?? 10);
  const name = defaultName(opts.userName);
  const logos = emailLogoUrls();
  const en = otpCopy.en;
  const ckb = otpCopy.ckb;
  const ar = otpCopy.ar;

  let html = loadTemplate('otp-2fa.html');
  if (!html) {
    html = `<p>${brand}: <strong>${opts.code}</strong></p>`;
  } else {
    html = fillTemplate(html, {
      LOGO_FAVICON_URL: logos.favicon,
      LOGO_WORDMARK_URL: logos.wordmark,
      BRAND_NAME: brand,
      USER_NAME: name,
      OTP_CODE: opts.code,
      EXPIRES_MINUTES: expires,
      SUPPORT_EMAIL: support,
      EYEBROW_EN: en.eyebrow,
      GREETING_EN: en.greeting(name),
      BODY_EN: en.body,
      EXPIRES_EN: en.expires(expires),
      IGNORE_EN: en.ignore,
      HELP_EN: en.help,
      EYEBROW_CKB: ckb.eyebrow,
      GREETING_CKB: ckb.greeting(name === 'there' ? 'ھاوڕێ' : name),
      BODY_CKB: ckb.body,
      EXPIRES_CKB: ckb.expires(expires),
      IGNORE_CKB: ckb.ignore,
      HELP_CKB: ckb.help,
      EYEBROW_AR: ar.eyebrow,
      GREETING_AR: ar.greeting(name === 'there' ? 'صديقي' : name),
      BODY_AR: ar.body,
      EXPIRES_AR: ar.expires(expires),
      IGNORE_AR: ar.ignore,
      HELP_AR: ar.help,
    });
  }

  const text = [
    `${brand} — ${en.subject}`,
    en.greeting(name),
    en.body,
    opts.code,
    en.expires(expires),
    '',
    ckb.body,
    ar.body,
    '',
    `${en.help} ${support}`,
  ].join('\n');

  return {
    to: opts.to,
    subject: `${brand} ${en.subject}`,
    html,
    text,
  } satisfies MailPayload;
}

export function buildContactAckEmail(opts: {
  to: string;
  userName?: string;
  locale?: string | null;
}) {
  const locale = normalizeEmailLocale(opts.locale);
  const copy = contactCopy[locale];
  const brand = mailFromName();
  const support = supportEmail();
  const name = defaultName(opts.userName);
  const logos = emailLogoUrls();
  const rtl = isRtlLocale(locale);
  const displayName =
    name === 'there'
      ? locale === 'ckb'
        ? 'ھاوڕێ'
        : locale === 'ar'
          ? 'صديقي'
          : name
      : name;

  let html = loadTemplate('contact-ack.html');
  if (!html) {
    html = `<p>${copy.body}</p>`;
  } else {
    html = fillTemplate(html, {
      LOGO_FAVICON_URL: logos.favicon,
      LOGO_WORDMARK_URL: logos.wordmark,
      BRAND_NAME: brand,
      LANG: locale,
      DIR: rtl ? 'rtl' : 'ltr',
      ALIGN: rtl ? 'right' : 'left',
      SUBJECT: copy.subject,
      EYEBROW: copy.eyebrow,
      GREETING: copy.greeting(displayName),
      BODY: copy.body,
      THANKS: copy.thanks,
      HELP: copy.help,
      SUPPORT_EMAIL: support,
    });
  }

  const text = [
    copy.greeting(displayName),
    copy.body,
    copy.thanks,
    `${copy.help} ${support}`,
  ].join('\n');

  return {
    to: opts.to,
    subject: `${brand} — ${copy.subject}`,
    html,
    text,
  } satisfies MailPayload;
}

/** Render filled HTML for browser preview (no send). */
export function previewOtpHtml(sample?: Partial<{ code: string; userName: string; expiresMinutes: number }>) {
  return buildOtpEmail({
    to: 'preview@lanicenter.com',
    code: sample?.code || '472959',
    userName: sample?.userName || 'Lani',
    expiresMinutes: sample?.expiresMinutes ?? 10,
  }).html;
}

export function previewContactHtml(locale: EmailLocale = 'en', userName = 'Lani') {
  return buildContactAckEmail({
    to: 'preview@lanicenter.com',
    userName,
    locale,
  }).html;
}

async function sendViaSmtp(payload: MailPayload) {
  const host = String(process.env.SMTP_HOST || '127.0.0.1').trim();
  const port = Number(process.env.SMTP_PORT || 587);
  const secure = String(process.env.SMTP_SECURE || '').trim() === '1';
  const user = String(process.env.SMTP_USER || '').trim();
  const pass = String(process.env.SMTP_PASS || '').trim();
  const rejectUnauthorized =
    String(process.env.SMTP_TLS_REJECT_UNAUTHORIZED || '0').trim() !== '0';

  const transport = nodemailer.createTransport({
    host,
    port,
    secure,
    auth: { user, pass },
    tls: { rejectUnauthorized },
    requireTLS: port === 587,
  });

  const info = await transport.sendMail({
    from: `"${mailFromName()}" <${mailFromAddress()}>`,
    replyTo: supportEmail(),
    to: payload.to,
    subject: payload.subject,
    html: payload.html,
    text: payload.text,
  });

  return { provider: 'smtp' as const, id: String(info.messageId || '') };
}

let sendpulseTokenCache: { token: string; expiresAt: number } | null = null;

async function getSendpulseAccessToken() {
  const staticKey = String(process.env.SENDPULSE_API_KEY || '').trim();
  if (staticKey) return staticKey;

  const now = Date.now();
  if (sendpulseTokenCache && sendpulseTokenCache.expiresAt > now + 60_000) {
    return sendpulseTokenCache.token;
  }
  const clientId = String(
    process.env.SENDPULSE_API_USER_ID || process.env.SENDPULSE_CLIENT_ID || ''
  ).trim();
  const clientSecret = String(
    process.env.SENDPULSE_API_SECRET || process.env.SENDPULSE_CLIENT_SECRET || ''
  ).trim();
  const res = await fetch('https://api.sendpulse.com/oauth/access_token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      grant_type: 'client_credentials',
      client_id: clientId,
      client_secret: clientSecret,
    }),
  });
  const body = (await res.json().catch(() => ({}))) as any;
  if (!res.ok || !body?.access_token) {
    const err = new Error(
      `SendPulse oauth ${res.status}: ${JSON.stringify(body?.error_description || body)}`
    );
    (err as any).status = res.status;
    throw err;
  }
  const expiresIn = Number(body.expires_in || 3600);
  sendpulseTokenCache = {
    token: String(body.access_token),
    expiresAt: now + Math.max(60, expiresIn) * 1000,
  };
  return sendpulseTokenCache.token;
}

async function sendViaSendpulse(payload: MailPayload) {
  const token = await getSendpulseAccessToken();
  const htmlB64 = Buffer.from(payload.html, 'utf8').toString('base64');
  const res = await fetch('https://api.sendpulse.com/smtp/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      email: {
        html: htmlB64,
        text: payload.text || undefined,
        subject: payload.subject,
        from: { name: mailFromName(), email: mailFromAddress() },
        to: [{ email: payload.to }],
        reply_to: { email: supportEmail() },
      },
    }),
  });
  const body = (await res.json().catch(() => ({}))) as any;
  if (!res.ok || body?.result === false) {
    const err = new Error(
      `SendPulse ${res.status}: ${JSON.stringify(body?.message || body?.error || body)}`
    );
    (err as any).status = res.status;
    throw err;
  }
  const id = body?.id || body?.data?.email_id || body?.email_id || '';
  return { provider: 'sendpulse' as const, id: String(id) };
}

async function sendViaBrevo(payload: MailPayload) {
  const key = String(process.env.BREVO_API_KEY || '').trim();
  const res = await fetch('https://api.brevo.com/v3/smtp/email', {
    method: 'POST',
    headers: {
      'api-key': key,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify({
      sender: { name: mailFromName(), email: mailFromAddress() },
      replyTo: { email: supportEmail() },
      to: [{ email: payload.to }],
      subject: payload.subject,
      htmlContent: payload.html,
      textContent: payload.text,
    }),
  });
  const body = (await res.json().catch(() => ({}))) as any;
  if (!res.ok) {
    const err = new Error(`Brevo ${res.status}: ${JSON.stringify(body?.message || body)}`);
    (err as any).status = res.status;
    throw err;
  }
  return { provider: 'brevo' as const, id: String(body?.messageId || '') };
}

async function sendViaResend(payload: MailPayload) {
  const key = String(process.env.RESEND_API_KEY || '').trim();
  const from = `${mailFromName()} <${mailFromAddress()}>`;
  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${key}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      from,
      reply_to: supportEmail(),
      to: [payload.to],
      subject: payload.subject,
      html: payload.html,
      text: payload.text,
    }),
  });
  const body = (await res.json().catch(() => ({}))) as any;
  if (!res.ok) {
    const err = new Error(
      `Resend ${res.status}: ${JSON.stringify(body?.message || body?.error || body)}`
    );
    (err as any).status = res.status;
    throw err;
  }
  return { provider: 'resend' as const, id: String(body?.id || '') };
}

async function sendViaProvider(id: MailProviderId, payload: MailPayload) {
  switch (id) {
    case 'brevo':
      return sendViaBrevo(payload);
    case 'sendpulse':
      return sendViaSendpulse(payload);
    case 'resend':
      return sendViaResend(payload);
    case 'smtp':
      return sendViaSmtp(payload);
  }
}

export async function sendTransactionalEmail(payload: MailPayload) {
  const chain = configuredProviders().filter((id) => remainingToday(id) > 0);
  if (!chain.length) {
    const configured = configuredProviders();
    if (!configured.length) {
      throw new Error(
        'Mail not configured (set BREVO_API_KEY / SENDPULSE_API_KEY / RESEND_API_KEY / SMTP_*)'
      );
    }
    throw new Error(
      `All configured mail providers exhausted for today (${configured.join(', ')})`
    );
  }

  const errors: string[] = [];
  for (const id of chain) {
    try {
      const result = await sendViaProvider(id, payload);
      recordSend(id);
      console.info(`[mail] sent via ${id} id=${result.id || '-'} to=${maskEmail(payload.to)}`);
      return result;
    } catch (err: any) {
      const msg = err?.message || String(err);
      const status = Number(err?.status || 0);
      console.error(`[mail] ${id} failed:`, msg);
      errors.push(`${id}: ${msg}`);
      if (isQuotaOrRateError(status, msg) && !isHourlyOnlyRateLimit(msg)) {
        markExhausted(id, msg);
      }
    }
  }

  throw new Error(`All mail providers failed: ${errors.join(' | ')}`);
}

export async function sendOtpEmail(opts: {
  to: string;
  code: string;
  userName?: string;
  expiresMinutes?: number;
}) {
  return sendTransactionalEmail(buildOtpEmail(opts));
}

export async function sendContactAckEmail(opts: {
  to: string;
  userName?: string;
  locale?: string | null;
}) {
  return sendTransactionalEmail(buildContactAckEmail(opts));
}

export const maskEmail = (email: string) => {
  const [u, d] = String(email || '').split('@');
  if (!u || !d) return '•••';
  const head = u.slice(0, Math.min(2, u.length));
  return `${head}•••@${d}`;
};
