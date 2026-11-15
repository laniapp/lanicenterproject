import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';
import { applyLaniSide } from './side.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// Always load server/.env only (single env for the whole backend).
// override: true so stale shell HOST_* values cannot shadow .env aliases.
// The process wins for side and production mode, so a copied env file cannot
// turn the homeserver into the work database.
const pinnedNodeEnv = process.env.NODE_ENV;
const pinnedSide = process.env.LANI_SIDE;
dotenv.config({ path: path.resolve(__dirname, '../../.env'), override: true });
if (pinnedNodeEnv) process.env.NODE_ENV = pinnedNodeEnv;
if (pinnedSide) process.env.LANI_SIDE = pinnedSide;
applyLaniSide();

process.env.TZ = 'Asia/Baghdad';

function requireSecret(name: string, value: string, minLen = 32): string {
  const v = String(value || '').trim();
  if (!v || v.length < minLen) {
    throw new Error(`${name} must be set to a strong value (min ${minLen} characters)`);
  }
  return v;
}

const jwtSecret = requireSecret('JWT_SECRET', process.env.JWT_SECRET || '');
const mediaRaw = String(process.env.MEDIA_SIGNING_SECRET || '').trim();
if (process.env.NODE_ENV === 'production') {
  if (!mediaRaw || mediaRaw.length < 32) {
    throw new Error('MEDIA_SIGNING_SECRET must be set (min 32 chars) in production');
  }
  if (mediaRaw === jwtSecret) {
    throw new Error('MEDIA_SIGNING_SECRET must differ from JWT_SECRET');
  }
}
const mediaSecret = mediaRaw || jwtSecret;

export const ENV = {
  /** public = homeserver. work = Supabase. */
  LANI_SIDE: process.env.LANI_SIDE === 'public' ? 'public' : 'work',
  PORT: process.env.PORT || '3000',
  DATABASE_URL: process.env.DATABASE_URL || '',
  JWT_SECRET: jwtSecret,
  MEDIA_SIGNING_SECRET: mediaSecret,
  BAZAAR_USD_IQD_RATE: parseFloat(process.env.BAZAAR_USD_IQD_RATE || '1475.00'),
  ALLOWED_ORIGINS: (process.env.ALLOWED_ORIGINS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean),
  NRX_EXCHANGE_RATES_URL: process.env.NRX_EXCHANGE_RATES_URL || '',
  OTPIQ_API_TOKEN: process.env.OTPIQ_API_TOKEN || '',
  /** Default delivery order. WhatsApp first, SMS if WhatsApp does not deliver. */
  OTPIQ_PROVIDER_CHAIN: process.env.OTPIQ_PROVIDER_CHAIN || 'whatsapp,sms',
  OTPIQ_SENDER_ID: process.env.OTPIQ_SENDER_ID || '',
  /** Unused for login codes. Login codes go through OTPIQ WhatsApp, then SMS. */
  WHATSAPP_TOKEN: process.env.WHATSAPP_TOKEN || '',
  WHATSAPP_PHONE_NUMBER_ID: process.env.WHATSAPP_PHONE_NUMBER_ID || '',
  WHATSAPP_OTP_TEMPLATE: process.env.WHATSAPP_OTP_TEMPLATE || 'authentication',
  WHATSAPP_OTP_TEMPLATE_LANG: process.env.WHATSAPP_OTP_TEMPLATE_LANG || 'en',
  WHATSAPP_API_VERSION: process.env.WHATSAPP_API_VERSION || 'v21.0',
  /** @deprecated VerifySpeed removed — unused; OTPIQ only. */
  VERIFYSPEED_SERVER_KEY: process.env.VERIFYSPEED_SERVER_KEY || '',
  /** @deprecated VerifySpeed removed. */
  VERIFYSPEED_CLIENT_KEY: process.env.VERIFYSPEED_CLIENT_KEY || '',
  OTP_AUTOFILL_HOST: process.env.OTP_AUTOFILL_HOST || '',
  OTP_BRAND_NAME: process.env.OTP_BRAND_NAME || 'Lani Center',
  /** Paid SMS/Telegram OTP on new-device seller login. Off by default (costs money).
   *  Security comes from the free factors: password + authenticator/passkey. */
  SELLER_DEVICE_OTP: String(process.env.SELLER_DEVICE_OTP || '').trim() === '1',
  APP_URL: process.env.APP_URL || '',
  /** Optional Slack/Discord webhook for weekly funnel leak reports. */
  FUNNEL_LEAK_WEBHOOK_URL: process.env.FUNNEL_LEAK_WEBHOOK_URL || '',
  /** Public API origin for webhooks (FIB/FastPay). Prefer api.* over marketing APP_URL. */
  API_PUBLIC_URL: (() => {
    const explicit = String(process.env.API_PUBLIC_URL || '').trim().replace(/\/$/, '');
    if (explicit) return explicit;
    const host = String(process.env.HOST_API || '').trim();
    if (host) return `https://${host.replace(/^https?:\/\//, '')}`;
    return String(process.env.APP_URL || '').trim().replace(/\/$/, '');
  })(),
  PUBLIC_DOMAIN: process.env.PUBLIC_DOMAIN || '',
  STOREFRONT_ORG_ID: process.env.STOREFRONT_ORG_ID || '',
  FIB_ENV: (process.env.FIB_ENV || 'stage').toLowerCase() === 'prod' ? 'prod' : 'stage',
  FIB_API_BASE: process.env.FIB_API_BASE || '',
  /** Optional storefront-wide FIB merchant (overrides empty seller settings). */
  FIB_CLIENT_ID: process.env.FIB_CLIENT_ID || '',
  FIB_CLIENT_SECRET: process.env.FIB_CLIENT_SECRET || '',
  FASTPAY_ENV: (process.env.FASTPAY_ENV || 'sandbox').toLowerCase() === 'production' ? 'production' : 'sandbox',
  FASTPAY_INIT_URL: process.env.FASTPAY_INIT_URL || '',
  FASTPAY_VALIDATE_URL: process.env.FASTPAY_VALIDATE_URL || '',
  FASTPAY_STORE_ID: process.env.FASTPAY_STORE_ID || '',
  FASTPAY_STORE_PASSWORD: process.env.FASTPAY_STORE_PASSWORD || '',
  ZAINCASH_ENV: (process.env.ZAINCASH_ENV || 'test').toLowerCase() === 'production' ? 'production' : 'test',
  /** API v2 (docs.zaincash.iq) — preferred when client id/secret are set. */
  ZAINCASH_BASE_URL: process.env.ZAINCASH_BASE_URL || '',
  ZAINCASH_CLIENT_ID: process.env.ZAINCASH_CLIENT_ID || '',
  ZAINCASH_CLIENT_SECRET: process.env.ZAINCASH_CLIENT_SECRET || '',
  /** Optional JWT verify key for redirect tokens (falls back to client secret). */
  ZAINCASH_API_KEY: process.env.ZAINCASH_API_KEY || '',
  /** Legacy JWT merchant API (test.zaincash.iq / api.zaincash.iq). */
  ZAINCASH_INIT_URL: process.env.ZAINCASH_INIT_URL || '',
  ZAINCASH_PAY_URL: process.env.ZAINCASH_PAY_URL || '',
  ZAINCASH_MERCHANT_ID: process.env.ZAINCASH_MERCHANT_ID || '',
  ZAINCASH_SECRET: process.env.ZAINCASH_SECRET || '',
  QI_API_BASE: process.env.QI_API_BASE || '',
  /** demo | sandbox | production — sandbox uses official UAT at uat-sandbox-3ds-api.qi.iq */
  QI_ENV: String(process.env.QI_ENV || '').trim(),
  QI_MERCHANT_ID: process.env.QI_MERCHANT_ID || '',
  /** Basic-auth username (defaults to terminal id when empty). */
  QI_USERNAME: process.env.QI_USERNAME || '',
  QI_SECRET: process.env.QI_SECRET || '',
  /** Qi Payment Gateway encryption public key (mobile SDK). PEM or base64. */
  QI_PUBLIC_KEY: process.env.QI_PUBLIC_KEY || '',
  /** Sandbox: skip 3-D Secure challenge (frictionless card). Default on when QI_ENV=sandbox. Set 0 to require OTP. */
  QI_SANDBOX_WITHOUT_AUTHENTICATE: String(
    process.env.QI_SANDBOX_WITHOUT_AUTHENTICATE ?? ''
  ).trim(),
  /** 1 = all wallets use local demo checkout (simulate paid/failed). Per-provider *_ENV=demo also works. */
  PAYMENTS_DEMO: String(process.env.PAYMENTS_DEMO || '').trim(),
  /** demo | sandbox | production */
  ASIAPAY_ENV: String(process.env.ASIAPAY_ENV || '').trim(),
  ASIAPAY_API_BASE: process.env.ASIAPAY_API_BASE || '',
  ASIAPAY_APP_KEY: process.env.ASIAPAY_APP_KEY || '',
  ASIAPAY_APP_SECRET: process.env.ASIAPAY_APP_SECRET || '',
  /** HS256 JWT signing secret from AsiaPay merchant onboarding. */
  ASIAPAY_PRIVATE_KEY: process.env.ASIAPAY_PRIVATE_KEY || '',
  ASIAPAY_APP_ID: process.env.ASIAPAY_APP_ID || '',
  ASIAPAY_MERCH_CODE: process.env.ASIAPAY_MERCH_CODE || '',
  OWNER_GATE_KEY: process.env.OWNER_GATE_KEY || '',
  /** Public hostnames (comma-separated). Empty = no host gate (local dev). */
  HOST_API: process.env.HOST_API || '',
  HOST_SELLERS: process.env.HOST_SELLERS || '',
  HOST_STAFF: process.env.HOST_STAFF || '',
  /** Unified APK/EXE + install-SSO host (replaces supplier./admin. download surfaces). */
  HOST_DOWNLOAD: process.env.HOST_DOWNLOAD || 'download.lanicenter.com',
  HOST_DOCS: process.env.HOST_DOCS || '',
  HOST_APP: process.env.HOST_APP || '',
  /** Facebook-style mobile storefront (phones → m.lanicenter.com). */
  HOST_MOBILE: process.env.HOST_MOBILE || 'm.lanicenter.com',
  /** Apex / marketing hosts (store landing) */
  HOST_ROOT: process.env.HOST_ROOT || '',
  PLAY_STORE_URL: process.env.PLAY_STORE_URL || '',
  APP_STORE_URL: process.env.APP_STORE_URL || '',
  /** Semver(+build) below this → blocking force update. Empty = disabled. */
  MIN_APP_VERSION: String(process.env.MIN_APP_VERSION || '').trim(),
  /** Soft update nudge when below this but >= MIN_APP_VERSION. */
  SOFT_MIN_APP_VERSION: String(process.env.SOFT_MIN_APP_VERSION || '').trim(),
  CLOUDFLARE_ACCOUNT_ID: process.env.CLOUDFLARE_ACCOUNT_ID || '',
  /** Free Google Translate — OFF by default; catalog/search use Gemini Flash (Google AI). */
  FREE_GOOGLE_TRANSLATE: String(process.env.FREE_GOOGLE_TRANSLATE ?? '0').trim(),
  /**
   * App AI (chatbot, translate, optional search expand).
   * Default = MWAPI OpenAI-compatible gateway (not Cursor Cloud Agents).
   * Buyer product search is classical by default — see SEARCH_AI_EXPAND.
   */
  GEMINI_ENABLED: String(process.env.GEMINI_ENABLED ?? '1').trim(),
  /**
   * Prefer MWAPI_API_KEY; GEMINI_API_KEY kept as alias for older .env files.
   * Never commit real keys.
   */
  GEMINI_API_KEY: String(
    process.env.MWAPI_API_KEY || process.env.GEMINI_API_KEY || ''
  ).trim(),
  /** OpenAI-compatible base URL (no trailing slash). Default MWAPI. */
  GEMINI_BASE_URL: String(
    process.env.MWAPI_BASE_URL ||
      process.env.GEMINI_BASE_URL ||
      'https://api.mwapi.dev/v1'
  ).trim(),
  /** Legacy single-model override; prefer AI_MODEL_FAST / AI_MODEL_KURDISH. */
  GEMINI_MODEL: String(
    process.env.GEMINI_MODEL ||
      process.env.AI_MODEL_KURDISH ||
      'claude-sonnet-5-5'
  ).trim(),
  /** Fast JSON / tags / moderation. */
  AI_MODEL_FAST: String(
    process.env.AI_MODEL_FAST || 'claude-haiku-5-5'
  ).trim(),
  AI_MODEL_FAST_FALLBACK: String(
    process.env.AI_MODEL_FAST_FALLBACK || 'claude-haiku-4-5'
  ).trim(),
  /** Sorani / Badini translations, chat, notifications. */
  AI_MODEL_KURDISH: String(
    process.env.AI_MODEL_KURDISH || 'claude-sonnet-5-5'
  ).trim(),
  AI_MODEL_KURDISH_FALLBACK: String(
    process.env.AI_MODEL_KURDISH_FALLBACK ||
      'claude-sonnet-4-6,claude-sonnet-5'
  ).trim(),
  /**
   * Optional provider pin for g4f-style proxies only.
   * Leave empty for MWAPI / Google.
   */
  GEMINI_PROVIDER: String(process.env.GEMINI_PROVIDER || '').trim(),
  /** Extra models after primary (legacy; 2-tier routing uses FAST/KURDISH fallbacks). */
  GEMINI_FALLBACK_MODELS: String(
    process.env.GEMINI_FALLBACK_MODELS ||
      process.env.AI_MODEL_KURDISH_FALLBACK ||
      'claude-sonnet-4-6,claude-sonnet-5'
  ).trim(),
  /** Ephemeral prompt cache + SHA-256 response cache (default on). */
  AI_PROMPT_CACHE: String(process.env.AI_PROMPT_CACHE ?? '1').trim(),
  AI_RESPONSE_CACHE: String(process.env.AI_RESPONSE_CACHE ?? '1').trim(),
  /**
   * Cheap mode: shopping chat skips a second dialect-normalize AI call
   * (uses local lexicon). Set AI_CHAT_DIALECT_NORMALIZE=1 for cloud normalize.
   */
  AI_CHAT_DIALECT_NORMALIZE: String(
    process.env.AI_CHAT_DIALECT_NORMALIZE ?? '0'
  ).trim(),
  /**
   * Buyer chat model tier. Default `fast` (Haiku) — Kurdish laws stay in the
   * system prompt. Set `kurdish` only if you need Sonnet for chat prose.
   * Product localize still uses AI_MODEL_KURDISH.
   */
  AI_CHAT_TASK: String(process.env.AI_CHAT_TASK || 'fast').trim(),
  /** Compare / review / multi-constraint shop questions. Defaults to the Kurdish model. */
  AI_MODEL_RESEARCH: String(
    process.env.AI_MODEL_RESEARCH || process.env.AI_MODEL_KURDISH || 'claude-sonnet-5-5'
  ).trim(),
  AI_MODEL_RESEARCH_FALLBACK: String(
    process.env.AI_MODEL_RESEARCH_FALLBACK || 'claude-sonnet-4-6'
  ).trim(),
  /** Cap chat completion tokens (default 420). */
  AI_CHAT_MAX_TOKENS: String(process.env.AI_CHAT_MAX_TOKENS || '420').trim(),
  /** Cap completion tokens unless caller overrides (saves $). */
  AI_MAX_TOKENS_DEFAULT: String(process.env.AI_MAX_TOKENS_DEFAULT || '280').trim(),
  /**
   * Live Gemini query-expand on /ai-search. Default OFF — search uses lexicon + BM25
   * + local embeddings + RRF (fast). Set SEARCH_AI_EXPAND=1 only if you want slow expand.
   */
  SEARCH_AI_EXPAND: String(process.env.SEARCH_AI_EXPAND ?? '0').trim(),
  /** Guest AI chat messages per Baghdad day (default 0). */
  AI_CHAT_GUEST_DAILY: String(process.env.AI_CHAT_GUEST_DAILY ?? '0').trim(),
  /** Free logged-in buyer AI chat messages per day (default 8). */
  AI_CHAT_FREE_DAILY: String(process.env.AI_CHAT_FREE_DAILY ?? '8').trim(),
  /** Market Plus AI chat messages per day (default 80). */
  AI_CHAT_PLUS_DAILY: String(process.env.AI_CHAT_PLUS_DAILY ?? '80').trim(),
  /** Pro AI chat messages per day (default 200). */
  AI_CHAT_PRO_DAILY: String(process.env.AI_CHAT_PRO_DAILY ?? '200').trim(),
  /** Plus-only Gemini dialect normalize before classical search (default 0). */
  SEARCH_DIALECT_NORMALIZE: String(process.env.SEARCH_DIALECT_NORMALIZE ?? '0').trim(),
  /**
   * Local ONNX multilingual embeddings for descriptive search (no cloud tokens).
   * Default on. Set LOCAL_EMBEDDINGS=0 to disable.
   */
  LOCAL_EMBEDDINGS: String(process.env.LOCAL_EMBEDDINGS ?? '1').trim(),
  /** Short in-memory cache for public storefront GETs (default on). */
  PUBLIC_GET_CACHE: String(process.env.PUBLIC_GET_CACHE ?? '1').trim(),
  /** Platform dropship: Amazon SP-API (optional). */
  AMAZON_DROPSHIP_ENABLED: String(process.env.AMAZON_DROPSHIP_ENABLED || '').trim(),
  AMAZON_SP_CLIENT_ID: process.env.AMAZON_SP_CLIENT_ID || '',
  AMAZON_SP_CLIENT_SECRET: process.env.AMAZON_SP_CLIENT_SECRET || '',
  AMAZON_SP_REFRESH_TOKEN: process.env.AMAZON_SP_REFRESH_TOKEN || '',
  /** Platform dropship: eBay OAuth (optional). */
  EBAY_DROPSHIP_ENABLED: String(process.env.EBAY_DROPSHIP_ENABLED || '').trim(),
  EBAY_OAUTH_TOKEN: process.env.EBAY_OAUTH_TOKEN || '',
  /**
   * Push: FCM (killed-app) + optional self-hosted ntfy (SSE while app alive).
   */
  FCM_SERVICE_ACCOUNT_JSON: String(process.env.FCM_SERVICE_ACCOUNT_JSON || '').trim(),
  FCM_SERVICE_ACCOUNT_FILE: String(
    process.env.FCM_SERVICE_ACCOUNT_FILE || 'secrets/firebase-adminsdk.json'
  ).trim(),
  NTFY_ENABLED: String(process.env.NTFY_ENABLED ?? '1').trim(),
  NTFY_BASE_URL: String(process.env.NTFY_BASE_URL || '').trim(),
  NTFY_PUBLIC_URL: String(process.env.NTFY_PUBLIC_URL || '').trim(),
  NTFY_TOKEN: String(process.env.NTFY_TOKEN || '').trim(),
  /** Local Nest POS sync API — proxied only at /api/pos on api.lanicenter.com. */
  POS_API_ORIGIN: String(
    process.env.POS_API_ORIGIN || 'http://127.0.0.1:3000'
  ).trim(),
  /** Shared with Nest POS_BOOTSTRAP_SECRET for seller → POS JWT mint. Production does not reuse the JWT secret. */
  POS_BOOTSTRAP_SECRET: (() => {
    const explicit = String(process.env.POS_BOOTSTRAP_SECRET || '').trim();
    if (explicit) return explicit;
    const nodeEnv = String(process.env.NODE_ENV || '').toLowerCase();
    if (nodeEnv === 'production' || nodeEnv === 'prod') return '';
    return String(process.env.JWT_SECRET || '').trim();
  })(),
  /** Chatwoot CE white-labeled as Lani Center Support (:3020). */
  SUPPORT_CHAT_UPSTREAM: String(
    process.env.SUPPORT_CHAT_UPSTREAM || 'http://127.0.0.1:3020'
  ).trim(),
  SUPPORT_CHAT_PUBLIC_HOST: String(
    process.env.SUPPORT_CHAT_PUBLIC_HOST || 'support.lanicenter.com'
  ).trim(),
  /** Cloudflare Access AUD for support desk (empty = Access check disabled). */
  SUPPORT_ACCESS_AUD: String(process.env.SUPPORT_ACCESS_AUD || '').trim(),
  /** e.g. lanicenter.cloudflareaccess.com */
  SUPPORT_ACCESS_TEAM_DOMAIN: String(process.env.SUPPORT_ACCESS_TEAM_DOMAIN || '').trim(),
  /** Shared secret from Cloudflare Worker support-gateway → treat request as support host. */
  SUPPORT_GATEWAY_SECRET: String(process.env.SUPPORT_GATEWAY_SECRET || '').trim(),
  /**
   * Unlisted staff entry path on support.* (e.g. /go/a8f3…).
   * Visiting it sets a desk cookie then redirects to /app. Not linked publicly.
   */
  SUPPORT_DESK_ENTRY_PATH: String(process.env.SUPPORT_DESK_ENTRY_PATH || '').trim(),
  /** HMAC secret for desk gate cookie. */
  SUPPORT_DESK_COOKIE_SECRET: String(process.env.SUPPORT_DESK_COOKIE_SECRET || '').trim(),
  /** Optional VPN egress allowlist (IPv4 or CIDR), comma-separated. */
  SUPPORT_DESK_CIDRS: String(process.env.SUPPORT_DESK_CIDRS || '').trim(),
  WEBAUTHN_RP_ID: process.env.WEBAUTHN_RP_ID || '',
  WEBAUTHN_ANDROID_ORIGINS: (process.env.WEBAUTHN_ANDROID_ORIGINS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean),
  /**
   * Comma-separated Google OAuth client IDs accepted as ID token `aud`
   * (Web + Android + iOS). Empty = Google login disabled.
   */
  GOOGLE_OAUTH_CLIENT_IDS: (process.env.GOOGLE_OAUTH_CLIENT_IDS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean)
};
