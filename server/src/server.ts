import express from 'express';
import cors from 'cors';
import compression from 'compression';
import helmet from 'helmet';
import { ENV } from './config/env.js';
import { PLAY_APPS, PLAY_APP_LIST, resolvePlayApp } from './config/playTesting.js';
import { prisma } from './db.js';
import { apiLimiter, authLimiter, emailSendLimiter, storefrontLimiter, aiSearchLimiter, webhookLimiter, authorizeApiKey, requirePermission } from './middleware/security.js';
import { queryCacheKey, shortPublicGetCache } from './middleware/publicGetCache.js';
import { cacheService } from './middleware/cache.js';
import { ntfyHostProxy, ntfyPathProxy } from './middleware/ntfyProxy.js';
import { posApiHostRedirect, posPathProxy } from './middleware/posProxy.js';
import {
  supportHostProxy,
  supportPathProxy,
  supportWsUpgrade
} from './middleware/supportChatProxy.js';
import { supportAccessGate } from './middleware/supportAccessGate.js';
import http from 'http';
import rateLimit from 'express-rate-limit';
import { AdminController } from './modules/adminController.js';
import { AuthController } from './modules/authController.js';
import { PlatformController, platformAuthorize } from './modules/platformController.js';
import { getRemoteConfig, refreshOperatorApiHosts, saveRemoteConfig } from './modules/remoteConfig.js';
import {
  registerPlatformPushToken,
  unregisterPlatformPushToken
} from './services/adminPush.js';
import { banPersonDevices, flagNotReceived, lookupPerson, sendPersonNote } from './services/peopleDesk.js';
import { rejectBannedDevice, rememberDevice } from './services/deviceBan.js';
import { attestDevice } from './services/deviceAttest.js';
import { issueDistribution, rejectUnofficialBuild } from './services/distributionGuard.js';
import { opsSessionAllowed } from './modules/opsPrincipals.js';
import { PlatformCategoriesController } from './modules/platformCategoriesController.js';
import { PlatformFinanceController } from './modules/platformFinanceController.js';
import { WalletController } from './modules/walletController.js';
import { PlatformOpsController } from './modules/platformOpsController.js';
import { OpsServicesController } from './modules/opsServicesController.js';
import {
  StorefrontController,
  authorizeBuyer,
  optionalBuyer,
  requireBuyerPhoneVerified,
} from './modules/storefrontController.js';
import { FunnelEventsController } from './modules/funnelEventsController.js';
import { LeadMagnetController } from './modules/leadMagnetController.js';
import { MarketplaceController } from './modules/marketplaceController.js';
import { PromotionsController } from './modules/promotionsController.js';
import { MarketplaceRoadmapController } from './modules/marketplaceRoadmapController.js';
import { PaymentWebhookController } from './modules/paymentWebhookController.js';
import { PaymentDemoController } from './modules/paymentDemoController.js';
import { AsiaPayDemoController } from './modules/asiapayDemoController.js';
import { SellerOpsController } from './modules/sellerOpsController.js';
import { SecurityAuditController } from './modules/securityAuditController.js';
import { PlatformSecurityAuditController } from './modules/platformSecurityAuditController.js';
import { KycController } from './modules/kycController.js';
import {
  postLiveDraft,
  getLiveDraft,
  clearLiveDraft,
  listLiveDrafts,
  getVisitorContext,
  streamLiveDrafts,
  liveDraftPostLimiter,
  liveDraftReadLimiter,
  liveDraftLimiter
} from './modules/supportLiveDraft.js';
import {
  chatSession,
  chatListMessages,
  chatSendMessage,
  chatSubmitCsat,
  chatToggleTyping,
  chatIdentify,
  supportChatUpload
} from './modules/supportChatBff.js';
import {
  createSupportDeskInvite,
  listSupportDeskInvites,
  revokeSupportDeskInvite
} from './modules/supportDeskInvites.js';
import {
  createInstallInvite,
  listInstallInvites,
  revokeInstallInvite,
  redeemInstallInvite,
  hasValidInstallDownloadCookie,
  verifyDlSig,
  streamInstallArtifact,
  mintSessionDlRedirect,
  consumeInstallInviteOnDownload,
  mintSelfUpdateLinkForAudience,
  mintSelfUpdateAbsoluteUrl
} from './modules/installInvites.js';
import { readOrgSecuritySession, readOrgSessionRawId, readPlatformSession, clearOrgSessionCookie, passwordSessionStamp } from './middleware/sessionCookies.js';
import { canonicalHostRedirect, earlySecurityHeaders, hostSurfaceGate, securityHeadersByHost } from './middleware/hostSurface.js';
import { mobileHostRedirect } from './middleware/mobileHostRedirect.js';
import { assetLinksForHost } from './config/androidAssetLinks.js';
import { requireSellerTenant, stripClientTenantOverrides, requirePhoneVerified } from './middleware/sellerTenant.js';
import { renderLani404, lani404ForHostRole } from './utils/lani404.js';
import { requireSellerCsrf, issueCsrfForSession } from './middleware/csrf.js';
import {
  browserTokenRejectedBody,
  isSellerBrowserClient,
  isSellerFlutterClient,
  stripBrowserTokenBypass
} from './middleware/sellerClientAuth.js';
import { isMfaEnrollmentPath } from './services/sellerLoginPipeline.js';
import { ensureMfaGrace, findLiveSessionByRawId, sha256 } from './services/sellerSecurityService.js';
import { mediaFailLimiter, signedUploadsMiddleware } from './utils/signedMedia.js';
import path from 'path';
import { fileURLToPath } from 'url';
import fs from 'fs';
import { i18nMiddleware } from './middleware/i18n.js';
import jwt from 'jsonwebtoken';
import { clientIp, geoToMetadata, isDirectLoopback, lookupIp } from './utils/ipLookup.js';
import {
  readPublishedAppVersion,
  readPublishedSellerAppVersion,
  readPublishedAdminAppVersion,
  readPublishedBuyerDesktopVersion,
  readPublishedSellerDesktopVersion,
  readPublishedAdminDesktopVersion,
  maxAppVersion,
  compareAppVersions,
  downloadPublicOrigin,
  buyerPublicOrigin,
  joinPublicDownload
} from './utils/publishedAppVersion.js';
import {
  normalizeEmailLocale,
  previewContactHtml,
  previewOtpHtml,
} from './services/mailService.js';
import { inboundEmailWebhook } from './controllers/inboundMailWebhook.js';

// Resolve __dirname in ES module context
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
app.disable('x-powered-by');

// Cloudflare Tunnel / reverse proxy sends X-Forwarded-For — required for rate-limit.
app.set('trust proxy', 1);
app.use(earlySecurityHeaders);

/** Self-hosted ntfy (before helmet/rate-limit so SSE is not mangled). */
app.use(ntfyHostProxy);
app.use(ntfyPathProxy);

/** Supplier POS Nest API — only via https://api.lanicenter.com/api/pos/* → :3000. */
app.use(posApiHostRedirect);
app.use(posPathProxy);

/** Worker gateway: support.lanicenter.com → app origin with secret header. */
app.use((req, _res, next) => {
  const secret = ENV.SUPPORT_GATEWAY_SECRET;
  if (
    secret &&
    String(req.headers['x-lani-support-gateway'] || '') === secret
  ) {
    req.headers.host = 'support.lanicenter.com';
    (req as any).hostRole = 'any';
    (req as any).laniSupportGateway = true;
  }
  next();
});

/** Lani Support desk (Chatwoot CE on :3020) via support.* host or widget paths. */
app.use(supportAccessGate);
app.use(supportHostProxy);
app.use(supportPathProxy);

/** Gzip JSON/HTML/CSS/JS — free bandwidth + CPU win behind Cloudflare. */
app.use(
  compression({
    threshold: 1024,
    filter: (req, res) => {
      if (req.headers['x-no-compression']) return false;
      return compression.filter(req, res);
    }
  })
);

/** Cache-Control for release artifacts (Cloudflare Free honors s-maxage). */
const releaseStaticHeaders = (res: express.Response, filePath: string) => {
  if (/\.json$/i.test(filePath)) {
    res.setHeader('Cache-Control', 'public, max-age=60, s-maxage=120');
  } else if (/\.(apk|zip|ipa|dmg|AppImage)$/i.test(filePath)) {
    res.setHeader('Cache-Control', 'public, max-age=86400, s-maxage=604800, immutable');
  } else {
    res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=600');
  }
};

// Alias hosts → canonical + /ku → /ckb (before surface gates).
app.use(canonicalHostRedirect);
// Facebook-style phone ↔ m.lanicenter.com (Client Hints + UA, not viewport).
app.use(mobileHostRedirect);

// Set up security & parsing middlewares
app.use(helmet({
  contentSecurityPolicy: false, // per-host CSP applied in securityHeadersByHost
  crossOriginEmbedderPolicy: false,
  // Default CORP cross-origin for API/media; seller HTML overrides to same-origin in hostSurface.
  crossOriginResourcePolicy: { policy: 'cross-origin' },
  strictTransportSecurity: {
    maxAge: 31536000,
    includeSubDomains: true,
    preload: true
  }
}));
app.use(securityHeadersByHost);

const corsOrigin = (origin: string | undefined, cb: (err: Error | null, allow?: boolean) => void) => {
  if (!origin) return cb(null, true); // same-origin / mobile / curl
  // Local Flutter web / hot-reload ports
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(origin)) return cb(null, true);
  if (ENV.ALLOWED_ORIGINS.includes(origin)) return cb(null, true);
  // Production: fail closed when allowlist is empty (do not reflect arbitrary Origins).
  const isProd =
    String(process.env.NODE_ENV || '').toLowerCase() === 'production' ||
    String(process.env.NODE_ENV || '').toLowerCase() === 'prod';
  if (!ENV.ALLOWED_ORIGINS.length && !isProd) return cb(null, true);
  return cb(null, false);
};
// CORS must run before hostSurfaceGate so browser OPTIONS preflight is not 404'd.
app.use(cors({ origin: corsOrigin, credentials: true }));
app.use(hostSurfaceGate);

/** Android App Links + iOS AASA — must 200 on each claimed host (no HTML redirect). */
app.get(['/.well-known/assetlinks.json', '/.well-known/apple-app-site-association'], (req, res) => {
  const host = String(req.headers['x-forwarded-host'] || req.headers.host || req.hostname || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');
  if (req.path === '/.well-known/apple-app-site-association') {
    // iOS association not published yet — keep empty object (valid JSON) rather than HTML 404.
    res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=600');
    res.setHeader('Content-Type', 'application/json');
    return res.status(200).json({});
  }
  const links = assetLinksForHost(host);
  if (!links.length) {
    return res.status(404).type('json').send('[]');
  }
  res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=600');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  return res.status(200).json(links);
});

// Inbound mail webhook (Cloudflare Email Worker) — consume raw body before JSON parser.
app.post(
  '/api/webhooks/inbound-email',
  webhookLimiter,
  express.raw({ type: () => true, limit: '25mb' }),
  (req, res, next) => {
    const ct = String(req.headers['content-type'] || '').toLowerCase();
    if (ct.includes('application/json') && Buffer.isBuffer(req.body)) {
      try {
        (req as any).body = JSON.parse(req.body.toString('utf8'));
      } catch {
        return res.status(400).json({ error: 'invalid_json' });
      }
    }
    return inboundEmailWebhook(req, res).catch(next);
  }
);

app.use(express.json({ limit: '25mb' }));
app.use(express.urlencoded({ extended: true, limit: '25mb' }));

// Layered API rate limit (auth/webhook keep tighter dedicated limiters).
app.use('/api', apiLimiter);
// Cookie-session CSRF + Origin checks for seller mutations.
app.use(requireSellerCsrf);

// Refuse a banned phone or computer before login or any later API call.
app.use('/api', async (req, res, next) => {
  try {
    if (await rejectBannedDevice(req, res)) return;
    if (await rejectUnofficialBuild(req, res)) return;
    await rememberDevice(req);
    return next();
  } catch (err) {
    return next(err);
  }
});

// After MFA grace expires, only enrollment/security API routes remain for Flutter.
// Web portal (/downloads) is never blocked — MFA enrollment is app-only.
app.use(async (req, res, next) => {
  try {
    const path = req.path || '';
    if (!path.startsWith('/api/')) return next();
    if (isMfaEnrollmentPath(path)) return next();
    const u = (req as any).user;
    // user may not be attached yet — check session lightly
    const live = (req as any).securitySession || (await readOrgSecuritySession(req));
    const staffId = u?.id || live?.row?.sellerStaffId;
    if (!staffId) return next();
    const grace = await ensureMfaGrace(String(staffId));
    if (grace?.blocked) {
      res.setHeader('Cache-Control', 'no-store');
      return res.status(403).json({
        error: 'Multi-factor authentication enrollment required.',
        errorKey: 'err_mfa_enrollment_required',
        mfaEnrollment: grace
      });
    }
    return next();
  } catch (err) {
    return next(err);
  }
});

// Enable i18n support
app.use(i18nMiddleware);

const UI_LANG_CODES = new Set(['en', 'ar', 'ckb', 'ku']);

const normalizeUiLang = (raw: unknown): string => {
  const x = String(raw || 'ckb').toLowerCase();
  if (x === 'ku') return 'ckb';
  return UI_LANG_CODES.has(x) ? x : 'ckb';
};

/** Strip /:lang prefix so existing panel routes still match. */
app.use((req, res, next) => {
  const pathOnly = req.path;
  const m = pathOnly.match(/^\/(en|ar|ckb|ku)(\/|$)/);
  if (!m) return next();

  const lang = normalizeUiLang(m[1]);
  res.locals.uiLang = lang;
  (req as any).uiLang = lang;

  const stripped = pathOnly.replace(/^\/(en|ar|ckb|ku)/, '') || '/';
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  req.url = stripped + qs;
  return next();
});

// Set response headers for layout direction based on detected language
app.use((req, res, next) => {
  // Prevent ngrok browser warning by setting header in response
  res.setHeader('ngrok-skip-browser-warning', 'true');

  const lang = (req as any).language || 'en';
  if (lang === 'ckb') {
    res.setHeader('Content-Language', 'ckb');
    res.setHeader('X-Layout-Direction', 'rtl');
  } else {
    res.setHeader('Content-Language', 'en');
    res.setHeader('X-Layout-Direction', 'ltr');
  }
  next();
});

const safeNextPath = (raw: unknown, fallback: string) => {
  const value = String(raw || '').trim();
  if (!value.startsWith('/') || value.startsWith('//') || value.includes('://')) return fallback;
  return value;
};

const requireOrgPageSession = async (req: express.Request, res: express.Response, next: express.NextFunction) => {
  const live = await readOrgSecuritySession(req);
  if (live?.row?.sellerStaffId) {
    (req as any).securitySession = live;
    return next();
  }
  const nextPath = encodeURIComponent(safeNextPath(req.originalUrl, '/downloads'));
  return res.redirect(302, `/login?next=${nextPath}`);
};

const docsPublicDir = path.join(__dirname, '../public/docs');
const docsStatic = express.static(docsPublicDir, {
  index: false,
  maxAge: '1h',
  setHeaders: releaseStaticHeaders
});
const sitePublicDir = path.join(__dirname, '../public/site');
const siteStatic = express.static(sitePublicDir, {
  index: false,
  maxAge: '1h',
  setHeaders: releaseStaticHeaders
});
const LANDING_CSS = `body.lani-landing{font-family:system-ui,sans-serif;padding:2.5rem 1.25rem 4rem;max-width:40rem;margin:auto;line-height:1.55;color:#0f172a;background:#f3f6fb}
.lani-landing h1{letter-spacing:-.03em;margin-bottom:.25rem}
.lani-landing h2{font-size:1.05rem;margin:1.6rem 0 .4rem}
.lani-landing .lead,.lani-landing p,.lani-landing li{color:#334155}
.lani-landing .meta{color:#64748b;font-size:.9rem}
.lani-landing nav{margin:1rem 0 1.5rem}
.lani-landing a{color:#2563eb}
.lani-landing ul{padding-inline-start:1.1rem}
.lani-landing li{margin:.45rem 0}
.lani-landing .actions{display:flex;flex-wrap:wrap;gap:.6rem}
.lani-landing .btn{display:inline-block;padding:.75rem 1.1rem;border-radius:12px;background:#fff;color:#0f172a;border:1px solid #cbd5e1;text-decoration:none;font-weight:700}
.lani-landing .btn-primary{background:#2563eb;color:#fff;border-color:#2563eb}
`;

/** Homepage stylesheet. public/site is not in git, so this route is the source of truth. */
app.get('/store-assets/css/landing.css', (_req, res) => {
  res.setHeader('Cache-Control', 'public, max-age=300');
  res.type('text/css; charset=utf-8').send(LANDING_CSS);
});

const TRAINING_CRAWLERS = [
  'Amazonbot',
  'Applebot-Extended',
  'Bytespider',
  'CCBot',
  'ClaudeBot',
  'Claude-Web',
  'anthropic-ai',
  'Diffbot',
  'Google-Extended',
  'Google-CloudVertexBot',
  'GPTBot',
  'omgili',
  'cohere-ai',
  'MistralAI-Training',
  'meta-externalagent',
  'PetalBot',
  'KimiBot'
];

/** Shop, privacy, and terms stay allowed. Training crawlers are named and blocked. */
const storeRobotsTxt = (origin: string) => {
  const blocks = TRAINING_CRAWLERS.map((name) => `User-agent: ${name}\nDisallow: /\n`).join('\n');
  return `User-agent: *\nAllow: /\n\n# Training crawlers. Search can still read the shop, privacy, and terms.\n${blocks}\nSitemap: ${origin}/sitemap.xml\n`;
};

const storeSitemapXml = (origin: string) => {
  const locs = ['/', '/privacy', '/terms', '/rules', '/returns', '/delete-account', '/chat', '/sell']
    .map((path) => `  <url><loc>${origin}${path}</loc></url>`)
    .join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${locs}\n</urlset>\n`;
};

app.get(['/robots.txt', '/sitemap.xml'], (req, res, next) => {
  const role = (req as any).hostRole;
  if (role && role !== 'app' && role !== 'any') return next();
  const origin = buyerPublicOrigin() || 'https://lanicenter.com';
  res.setHeader('Cache-Control', 'public, max-age=300');
  if (req.path === '/sitemap.xml') {
    return res.type('application/xml; charset=utf-8').send(storeSitemapXml(origin));
  }
  return res.type('text/plain; charset=utf-8').send(storeRobotsTxt(origin));
});

/** Customer store CSS/JS — available on app + local hosts without colliding with seller /css */
app.use(
  '/store-assets',
  express.static(path.join(__dirname, '../site-pages/assets'), {
    index: false,
    maxAge: '5m',
  })
);
app.use(
  '/store-assets',
  express.static(sitePublicDir, {
    index: false,
    maxAge: 0,
    setHeaders: (res, filePath) => {
      // Versioned via ?v= on HTML links; keep edge/browser from pinning old CSS/JS.
      if (/\.(css|js)$/i.test(filePath)) {
        res.setHeader('Cache-Control', 'public, max-age=60, must-revalidate');
      } else if (/\.(woff2?|png|jpe?g|webp|svg|ico)$/i.test(filePath)) {
        res.setHeader('Cache-Control', 'public, max-age=3600, s-maxage=86400');
      }
    }
  })
);
/** Version JSON under site/releases — never expose .apk files on the website. */
app.use('/releases', (req, res, next) => {
  if (/\.apk$/i.test(req.path)) {
    return res.redirect(302, PLAY_APPS.buyer.storeUrl);
  }
  return next();
});
app.use(
  '/releases',
  express.static(path.join(sitePublicDir, 'releases'), {
    index: false,
    maxAge: '1d',
    setHeaders: releaseStaticHeaders
  })
);

/** Landing page ships as a deployed asset under `public/site`, not via the
 *  repo — a missing file degrades to `/downloads` rather than 500ing the apex. */
const chosenPublicLang = (req: express.Request): '' | 'ckb' | 'en' => {
  const queryLang = typeof req.query?.lang === 'string' ? req.query.lang : '';
  if (queryLang === 'ckb' || queryLang === 'en') return queryLang;
  const cookieLang = /(?:^|;\s*)lani_lang=(ckb|en)(?:;|$)/.exec(req.headers.cookie || '');
  if (cookieLang?.[1] === 'en' || cookieLang?.[1] === 'ckb') return cookieLang[1];
  return '';
};

/** The public HTML defaults to Kurdish. The header matches that, unless the visitor chose English. */
const applyPublicPageLanguage = (req: express.Request, res: express.Response, html: string): string => {
  const chosen = chosenPublicLang(req);
  const lang = chosen || 'ckb';
  res.setHeader('Content-Language', lang);
  res.setHeader('X-Layout-Direction', lang === 'en' ? 'ltr' : 'rtl');
  if (!chosen) return html;
  const secure = Boolean(req.secure || req.headers['x-forwarded-proto'] === 'https');
  res.append(
    'Set-Cookie',
    `lani_lang=${chosen}; Path=/; Max-Age=31536000; SameSite=Lax${secure ? '; Secure' : ''}`,
  );
  res.setHeader('Vary', 'Cookie');
  res.setHeader('Cache-Control', 'private, max-age=300');
  return publicPageHtml(html, chosen);
};

const publicPageHtml = (html: string, lang: 'ckb' | 'en'): string => {
  const withLang = html.replace(
    /<html\b[^>]*>/i,
    `<html lang="${lang}" dir="${lang === 'en' ? 'ltr' : 'rtl'}">`,
  );
  if (lang !== 'en') return withLang;
  return withLang
    .replace('/store-assets/fonts/vazirmatn.woff2', '/store-assets/fonts/nunito-sans.woff2')
    .replace(/<title\b([^>]*)>[\s\S]*?<\/title>/i, (full, attrs: string) => {
      const en = /data-en="([^"]*)"/.exec(attrs);
      return en ? `<title${attrs}>${en[1]}</title>` : full;
    })
    .replace(/<meta\b[^>]*>/gi, (tag) => {
      if (!/\b(?:name="description"|property="og:description"|property="og:title")/.test(tag)) return tag;
      const en = /\bdata-en="([^"]*)"/.exec(tag);
      return en ? tag.replace(/\bcontent="[^"]*"/, `content="${en[1]}"`) : tag;
    });
};

const renderSiteIndex = (): string | null => {
  const candidates = [
    path.join(__dirname, '../site-pages/index.html'),
    path.join(sitePublicDir, 'index.html'),
  ];
  for (const file of candidates) {
    try {
      return fs.readFileSync(file, 'utf8');
    } catch {
      /* try the next copy */
    }
  }
  return null;
};

const isStoreLandingHost = (role: unknown) => role === 'app';

const isLocalDevHost = (req: express.Request) => {
  const host = String(req.headers.host || req.hostname || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');
  return host === '127.0.0.1' || host === 'localhost' || host === '::1';
};

/** Legacy admin./supplier. hosts — SSO + version JSON only; binaries live on download.*. */
const redirectRetiredOpsHost = (
  req: express.Request,
  res: express.Response,
  kind: 'staff' | 'sellers'
) => {
  const dl = downloadPublicOrigin().replace(/\/$/, '');
  const pathOnly = String(req.path || '/');
  const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  // Keep opaque SSO redeem on the same host if already there; otherwise send to download.*.
  if (
    pathOnly === '/go' ||
    pathOnly.startsWith('/go/') ||
    pathOnly === '/install' ||
    pathOnly.startsWith('/install/') ||
    pathOnly === '/dl' ||
    pathOnly.startsWith('/dl/')
  ) {
    return res.redirect(302, `${dl}${pathOnly}${q}`);
  }
  if (pathOnly.startsWith('/download')) {
    const appQ =
      kind === 'staff' ? 'admin' : kind === 'sellers' ? 'supplier' : 'buyer';
    const sep = q ? `${q}&` : '?';
    // Preserve existing ?app= if present.
    if (/[?&]app=/i.test(q)) {
      return res.redirect(302, `${dl}${pathOnly}${q}`);
    }
    return res.redirect(302, `${dl}${pathOnly}${sep}app=${appQ}`);
  }
  // Landing / stray HTML → unified download portal
  return res.redirect(302, `${dl}/`);
};

/** Pretty storefront URLs: /product.html?… → /product?… (before static serves the file). */
const sitePrettySlugByHtml: Record<string, string> = {
  '/index.html': '',
  '/shop.html': 'shop',
  '/product.html': 'product',
  '/search.html': 'shop',
  '/deals.html': 'shop',
  '/marketplace.html': 'shop',
  '/cart.html': 'cart',
  '/checkout.html': 'checkout',
  '/wishlist.html': 'wishlist',
  '/account.html': 'account',
  '/login.html': 'login',
  '/register.html': 'register',
  '/orders.html': 'orders',
  '/privacy.html': 'privacy',
  '/privacy-policy.html': 'privacy-policy',
  '/terms.html': 'terms',
  '/rules.html': 'rules',
  '/returns.html': 'returns',
  '/sell.html': 'sell',
  '/delete-account.html': 'delete-account',
  '/supplier.html': 'supplier',
  '/suppliers.html': 'suppliers',
  '/rfq.html': 'rfq',
};
app.use((req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const slug = sitePrettySlugByHtml[req.path];
  if (slug === undefined) return next();
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  return res.redirect(301, `/${slug}${qs}`);
});

// Docs / store landings (before seller dashboard redirect).
app.use((req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'docs') return docsStatic(req, res, next);
  if (isStoreLandingHost(role) || (role === 'any' && isLocalDevHost(req))) {
    return siteStatic(req, res, next);
  }
  return next();
});

const sendHostNotFound = (req: express.Request, res: express.Response) => {
  const role = (req as any).hostRole || 'any';
  res.status(404);
  if (role === 'api') {
    res.removeHeader('X-Lani-Surface');
    return res.type('text/plain').send('');
  }
  const html = renderLani404(lani404ForHostRole(role));
  if (role === 'app') return res.type('html').send(applyPublicPageLanguage(req, res, html));
  return res.type('html').send(html);
};

// Org panel at site root; legacy /admin/* redirects below.
app.get('/', (req, res) => {
  const role = (req as any).hostRole;
  // API host root — blank 404 (no product name, no HTML).
  if (role === 'api') {
    res.removeHeader('X-Lani-Surface');
    return res.status(404).type('text/plain').send('');
  }
  if (role === 'docs') {
    return res.sendFile(path.join(docsPublicDir, 'index.html'));
  }
  if (isStoreLandingHost(role)) {
    const siteIndex = renderSiteIndex();
    if (siteIndex !== null) return res.type('html').send(applyPublicPageLanguage(req, res, siteIndex));
    // Missing landing asset — still serve a usable store page.
    const origin = buyerPublicOrigin() || 'https://lanicenter.com';
    res.setHeader('Content-Language', 'en');
    res.setHeader('X-Layout-Direction', 'ltr');
    res.setHeader('Cache-Control', 'public, max-age=300');
    return res.type('html').send(
      `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>Lani</title>
<meta name="description" content="Online marketplace for Iraq and Kurdistan. Shop retail and wholesale from trusted local sellers. Prices are in IQD."/>
<link rel="canonical" href="${origin}/"/>
<meta property="og:type" content="website"/>
<meta property="og:title" content="Lani"/>
<meta property="og:description" content="Online marketplace for Iraq and Kurdistan. Shop retail and wholesale from trusted local sellers."/>
<meta property="og:url" content="${origin}/"/>
<link rel="stylesheet" href="/store-assets/css/landing.css"/></head>
<body class="lani-landing">
<h1>Lani</h1>
<p class="lead">Online marketplace for Iraq and Kurdistan. Shop retail and wholesale from trusted local sellers. Prices are in IQD.</p>
<p class="actions"><a class="btn btn-primary" href="${PLAY_APPS.buyer.storeUrl}">Get the buyer app</a></p>
<p class="lead"><a href="/privacy">Privacy</a> · <a href="/terms">Terms</a> · <a href="mailto:contact@lanicenter.com">contact@lanicenter.com</a></p>
</body></html>`
    );
  }
  // Unified installer host
  if (role === 'download') {
    return res.type('html').send(
      `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>Lani | Get the apps</title>
<meta name="description" content="Get the Lani apps from Google Play."/>
<link rel="stylesheet" href="/store-assets/css/landing.css"/></head>
<body class="lani-landing">
<h1>Lani</h1>
<p class="lead">No APK downloads on the website. Use Google Play, a deeplink, or ask to join a tester group. The owner approves testers.</p>
<p class="actions">
<a class="btn btn-primary" href="/join">Join all tester groups</a>
<a class="btn" href="${PLAY_APPS.buyer.storeUrl}">Buyer on Play</a>
<a class="btn" href="${PLAY_APPS.buyer.deepLink}">Open buyer app</a>
</p>
<ul>
${PLAY_APP_LIST.map(
  (a) =>
    `<li><strong>${a.label}</strong>: <a href="${a.groupUrl}">Ask to join group</a> · <a href="${a.testingUrl}">Play testing</a> · <a href="${a.storeUrl}">Store</a> · <a href="${a.deepLink}">Open</a></li>`,
).join('')}
</ul>
</body></html>`
    );
  }
  if (role === 'any' && isLocalDevHost(req)) {
    const siteIndex = renderSiteIndex();
    if (siteIndex !== null) return res.type('html').send(applyPublicPageLanguage(req, res, siteIndex));
  }
  // Legacy staff / sellers hosts → buyer store APK download (download.* still CF-404).
  if (role === 'staff') return redirectRetiredOpsHost(req, res, 'staff');
  if (role === 'sellers') return redirectRetiredOpsHost(req, res, 'sellers');
  return redirectRetiredOpsHost(req, res, 'sellers');
});

const sellerReleasesDir = path.join(__dirname, '../public/seller/releases');

type SellerReleaseSpec = {
  files: string[];
  downloadName: string;
  contentType: string;
  uploadHint: string;
};

const SELLER_RELEASES: Record<string, SellerReleaseSpec> = {
  android: {
    files: ['lanicenter-supplier.apk'],
    downloadName: 'lanicenter.apk',
    contentType: 'application/vnd.android.package-archive',
    uploadHint: 'server/public/seller/releases/lanicenter-<version>.apk'
  },
  windows: {
    files: [
      'lanicenter-supplier-windows.exe',
      'lanicenter-supplier.exe',
      'lanicenter-supplier-windows.zip'
    ],
    downloadName: 'LaniCenter-Supplier-Setup.exe',
    contentType: 'application/octet-stream',
    uploadHint: 'server/public/seller/releases/lanicenter-supplier-windows.exe'
  },
  linux: {
    files: [
      'lanicenter-supplier-linux.deb',
      'lanicenter-supplier-linux.zip',
      'lanicenter-supplier.AppImage'
    ],
    downloadName: 'lanicenter-supplier-linux.deb',
    contentType: 'application/vnd.debian.binary-package',
    uploadHint: 'server/public/seller/releases/lanicenter-supplier-linux.deb'
  },
  ios: {
    files: ['lanicenter-supplier.ipa'],
    downloadName: 'LaniCenter-Supplier.ipa',
    contentType: 'application/octet-stream',
    uploadHint: 'server/public/seller/releases/lanicenter-supplier.ipa'
  }
};

/** Prefer versioned supplier APK from apk-version.json (lanicenter-1.0.1.apk). */
const resolveSellerAndroidRelease = (): { abs: string; downloadName: string } | null => {
  const releasesRoot = path.resolve(sellerReleasesDir);
  const metaPath = path.join(sellerReleasesDir, 'apk-version.json');
  try {
    if (fs.existsSync(metaPath)) {
      const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8')) as {
        file?: string;
        downloadName?: string;
        versionName?: string;
      };
      const fileName = String(meta.file || '').trim();
      if (fileName && /^lanicenter-[\w.-]+\.apk$/i.test(fileName)) {
        const abs = path.join(sellerReleasesDir, fileName);
        if (fs.existsSync(abs)) {
          const real = fs.realpathSync(abs);
          if (real.startsWith(releasesRoot)) {
            const downloadName =
              String(meta.downloadName || '').trim() ||
              (meta.versionName ? `lanicenter-${meta.versionName}.apk` : fileName);
            return { abs: real, downloadName };
          }
        }
      }
    }
  } catch {
    /* fall through */
  }

  // Newest lanicenter-<semver>.apk in the releases dir.
  try {
    const versioned = fs
      .readdirSync(sellerReleasesDir)
      .filter((n) => /^lanicenter-\d+\.\d+\.\d+.*\.apk$/i.test(n))
      .map((n) => {
        const abs = path.join(sellerReleasesDir, n);
        return { n, abs, mtime: fs.statSync(abs).mtimeMs };
      })
      .sort((a, b) => b.mtime - a.mtime);
    if (versioned[0]) {
      const real = fs.realpathSync(versioned[0].abs);
      if (real.startsWith(releasesRoot)) {
        return { abs: real, downloadName: versioned[0].n };
      }
    }
  } catch {
    /* fall through */
  }

  const stable = path.join(sellerReleasesDir, 'lanicenter-supplier.apk');
  try {
    if (fs.existsSync(stable)) {
      const real = fs.realpathSync(stable);
      if (real.startsWith(releasesRoot)) {
        return { abs: real, downloadName: 'lanicenter-supplier.apk' };
      }
    }
  } catch {
    /* ignore */
  }
  return null;
};

const requireSellerDownloadSession = async (req: express.Request, res: express.Response) => {
  if (hasValidInstallDownloadCookie(req, 'SUPPLIER')) return true;
  stripBrowserTokenBypass(req);
  const live = await readOrgSecuritySession(req);
  if (live?.row?.sellerStaffId) return true;
  if (isSellerBrowserClient(req)) return false;
  return attachUserFromBearer(req, res);
};

const sendSellerReleasePending = (res: express.Response, uploadHint: string) =>
  res.status(404).type('text/plain').send(`Release not uploaded yet. Place build at ${uploadHint}`);

const sendDownloadAuthRequired = (res: express.Response) =>
  res.status(401).type('text/plain').send('Sign in via the desktop or mobile app to download.');

const sendSellerReleaseFile = async (
  req: express.Request,
  res: express.Response,
  platform: keyof typeof SELLER_RELEASES
) => {
  const ok = await requireSellerDownloadSession(req, res);
  if (!ok) {
    return sendDownloadAuthRequired(res);
  }
  const spec = SELLER_RELEASES[platform];
  let found = '';
  let downloadName = spec.downloadName;

  if (platform === 'android') {
    return res.redirect(302, PLAY_APPS.supplier.storeUrl);
  }
  {
    for (const name of spec.files) {
      const abs = path.join(sellerReleasesDir, name);
      try {
        if (!fs.existsSync(abs)) continue;
        const real = fs.realpathSync(abs);
        if (!real.startsWith(path.resolve(sellerReleasesDir))) continue;
        found = real;
        // Prefer friendly download names from the release spec (Setup.exe / .deb).
        downloadName = spec.downloadName || path.basename(real);
        break;
      } catch {
        /* try next */
      }
    }
  }

  if (!found) return sendSellerReleasePending(res, spec.uploadHint);
  return sendApkRelease(res, found, downloadName, spec.contentType);
};

/** APK/binary release: ranged GETs (parallel clients) + short public cache. */
const sendApkRelease = (
  res: express.Response,
  absPath: string,
  downloadName: string,
  contentType = 'application/vnd.android.package-archive'
) => {
  let size = 0;
  try {
    size = fs.statSync(absPath).size;
  } catch {
    /* ignore */
  }
  res.setHeader('Content-Type', contentType);
  res.setHeader('Content-Disposition', `attachment; filename="${downloadName}"`);
  res.setHeader('Accept-Ranges', 'bytes');
  res.setHeader('Cache-Control', 'public, max-age=300, immutable');
  if (size > 0) res.setHeader('Content-Length', String(size));
  return res.sendFile(absPath, {
    acceptRanges: true,
    cacheControl: false,
    lastModified: true,
    etag: true,
  });
};

const staffReleasesDir = path.join(__dirname, '../public/staff/releases');

type StaffReleaseSpec = {
  files: string[];
  downloadName: string;
  contentType: string;
  uploadHint: string;
};

const STAFF_RELEASES: Record<string, StaffReleaseSpec> = {
  android: {
    files: ['lanicenter-admin.apk'],
    downloadName: 'lanicenter-admin.apk',
    contentType: 'application/vnd.android.package-archive',
    uploadHint: 'server/public/staff/releases/lanicenter-admin-<version>.apk'
  },
  windows: {
    files: [
      'lanicenter-admin-windows.exe',
      'lanicenter-admin.exe',
      'lanicenter-admin-windows.zip'
    ],
    downloadName: 'lanicenter-admin-windows-setup.exe',
    contentType: 'application/octet-stream',
    uploadHint: 'server/public/staff/releases/lanicenter-admin-windows.exe'
  },
  macos: {
    files: ['lanicenter-admin-macos.dmg', 'lanicenter-admin-macos.zip', 'lanicenter-admin.dmg'],
    downloadName: 'lanicenter-admin-macos.dmg',
    contentType: 'application/octet-stream',
    uploadHint: 'server/public/staff/releases/lanicenter-admin-macos.dmg'
  },
  linux: {
    files: [
      'lanicenter-admin-linux.deb',
      'lanicenter-admin-linux.AppImage',
      'lanicenter-admin-linux.zip',
      'lanicenter-admin.AppImage'
    ],
    downloadName: 'lanicenter-admin-linux.deb',
    contentType: 'application/vnd.debian.binary-package',
    uploadHint: 'server/public/staff/releases/lanicenter-admin-linux.deb'
  }
};

const resolveStaffAndroidRelease = (): { abs: string; downloadName: string } | null => {
  const releasesRoot = path.resolve(staffReleasesDir);
  const metaPath = path.join(staffReleasesDir, 'apk-version.json');
  try {
    if (fs.existsSync(metaPath)) {
      const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8')) as {
        file?: string;
        downloadName?: string;
        versionName?: string;
      };
      const fileName = String(meta.file || '').trim();
      if (fileName && /^lanicenter-admin-[\w.-]+\.apk$/i.test(fileName)) {
        const abs = path.join(staffReleasesDir, fileName);
        if (fs.existsSync(abs)) {
          const real = fs.realpathSync(abs);
          if (real.startsWith(releasesRoot)) {
            const downloadName =
              String(meta.downloadName || '').trim() ||
              (meta.versionName ? `lanicenter-admin-${meta.versionName}.apk` : fileName);
            return { abs: real, downloadName };
          }
        }
      }
    }
  } catch {
    /* fall through */
  }
  try {
    const versioned = fs
      .readdirSync(staffReleasesDir)
      .filter((n) => /^lanicenter-admin-\d+\.\d+\.\d+.*\.apk$/i.test(n))
      .map((n) => {
        const abs = path.join(staffReleasesDir, n);
        return { n, abs, mtime: fs.statSync(abs).mtimeMs };
      })
      .sort((a, b) => b.mtime - a.mtime);
    if (versioned[0]) {
      const real = fs.realpathSync(versioned[0].abs);
      if (real.startsWith(releasesRoot)) {
        return { abs: real, downloadName: versioned[0].n };
      }
    }
  } catch {
    /* fall through */
  }
  const stable = path.join(staffReleasesDir, 'lanicenter-admin.apk');
  try {
    if (fs.existsSync(stable)) {
      const real = fs.realpathSync(stable);
      if (real.startsWith(releasesRoot)) {
        return { abs: real, downloadName: 'lanicenter-admin.apk' };
      }
    }
  } catch {
    /* ignore */
  }
  return null;
};

/** Cookie session, platform Flutter Bearer JWT, or install SSO download cookie. */
const requirePlatformDownloadAuth = async (req: express.Request): Promise<boolean> => {
  if (hasValidInstallDownloadCookie(req, 'ADMIN')) return true;
  const sess = readPlatformSession(req);
  if (sess?.u) {
    const cookieUser = await prisma.platformOperator.findUnique({
      where: { id: String(sess.u) },
      select: { id: true, email: true, role: true, isActive: true },
    });
    if (opsSessionAllowed(cookieUser)) return true;
  }
  const authHeader = String(req.headers.authorization || '');
  if (!authHeader.toLowerCase().startsWith('bearer ')) return false;
  const token = authHeader.slice(7).trim();
  if (!token) return false;
  try {
    const decoded: any = jwt.verify(token, ENV.JWT_SECRET, { algorithms: ['HS256'] });
    if (decoded?.typ !== 'platform' || !decoded?.platformOperatorId) return false;
    const user = await prisma.platformOperator.findUnique({
      where: { id: String(decoded.platformOperatorId) },
      select: { id: true, email: true, role: true, isActive: true },
    });
    return opsSessionAllowed(user);
  } catch {
    return false;
  }
};

const sendStaffReleaseFile = async (
  req: express.Request,
  res: express.Response,
  platform: keyof typeof STAFF_RELEASES
) => {
  if (!(await requirePlatformDownloadAuth(req))) {
    return sendDownloadAuthRequired(res);
  }
  const spec = STAFF_RELEASES[platform];
  let found = '';
  let downloadName = spec.downloadName;

  if (platform === 'android') {
    return res.status(404).type('text/plain').send('Lani OPS is the desktop app. It is not installed on a phone.');
  }
  {
    for (const name of spec.files) {
      const abs = path.join(staffReleasesDir, name);
      try {
        if (!fs.existsSync(abs)) continue;
        const real = fs.realpathSync(abs);
        if (!real.startsWith(path.resolve(staffReleasesDir))) continue;
        found = real;
        downloadName = spec.downloadName || path.basename(real);
        break;
      } catch {
        /* try next */
      }
    }
  }

  if (!found) return sendSellerReleasePending(res, spec.uploadHint);
  return sendApkRelease(res, found, downloadName, spec.contentType);
};

/**
 * Android install links — website never serves APK files.
 * Redirects to Google Play / closed-testing (and optional deeplink via /join).
 * Authenticated SSO self-update remains on /dl/* only.
 */
app.get(['/download', '/download/apk', '/download/android'], (req, res) => {
  const role = (req as any).hostRole || 'any';
  const appQ = String(req.query.app || '').toLowerCase();
  let which = resolvePlayApp(appQ);
  if (role === 'staff' || appQ === 'admin' || appQ === 'staff') which = PLAY_APPS.admin;
  else if (role === 'sellers' || appQ === 'supplier' || appQ === 'seller' || appQ === 'sellers') {
    which = PLAY_APPS.supplier;
  } else if (
    role === 'download' ||
    isStoreLandingHost(role) ||
    appQ === 'buyer' ||
    appQ === 'store' ||
    (role === 'any' && !appQ)
  ) {
    which = PLAY_APPS.buyer;
  }
  const dest =
    String(req.query.mode || '').toLowerCase() === 'testing' ? which.testingUrl : which.storeUrl;
  return res.redirect(302, dest);
});

app.get(['/join', '/testers', '/join.html', '/testers.html'], (_req, res) => {
  const joinFile = path.join(sitePublicDir, 'join.html');
  if (fs.existsSync(joinFile)) return res.sendFile(joinFile);
  return res.redirect(302, PLAY_APPS.buyer.groupUrl);
});

app.get('/download/windows', (req, res) => {
  const role = (req as any).hostRole || 'any';
  const appQ = String(req.query.app || '').toLowerCase();
  if (role === 'staff' || appQ === 'admin' || appQ === 'staff') {
    return sendStaffReleaseFile(req, res, 'windows');
  }
  if (role === 'sellers' || appQ === 'supplier' || appQ === 'seller' || appQ === 'sellers') {
    return sendSellerReleaseFile(req, res, 'windows');
  }
  if (role === 'download' || isStoreLandingHost(role) || appQ === 'buyer') {
    // Buyer Windows installer lives under site/releases (public).
    const siteReleases = path.join(sitePublicDir, 'releases');
    const candidates = [
      'lanicenter-windows.exe',
      'lanicenter-setup.exe',
      'lanicenter.exe',
    ];
    for (const name of candidates) {
      const abs = path.join(siteReleases, name);
      try {
        if (!fs.existsSync(abs)) continue;
        return sendApkRelease(res, fs.realpathSync(abs), name, 'application/octet-stream');
      } catch {
        /* try next */
      }
    }
    return res.status(404).type('text/plain').send('Buyer Windows release not uploaded yet.');
  }
  return sendSellerReleaseFile(req, res, 'windows');
});
app.get('/download/ios', (req, res) => sendSellerReleaseFile(req, res, 'ios'));
app.get('/download/macos', (req, res) => {
  const role = (req as any).hostRole || 'any';
  const appQ = String(req.query.app || '').toLowerCase();
  if (role === 'staff' || appQ === 'admin' || appQ === 'staff') {
    return sendStaffReleaseFile(req, res, 'macos');
  }
  return res.status(404).type('text/plain').send('Not Found');
});
app.get('/download/linux', (req, res) => {
  const role = (req as any).hostRole || 'any';
  const appQ = String(req.query.app || '').toLowerCase();
  if (role === 'staff' || appQ === 'admin' || appQ === 'staff') {
    return sendStaffReleaseFile(req, res, 'linux');
  }
  if (role === 'sellers' || appQ === 'supplier' || appQ === 'seller' || appQ === 'sellers') {
    return sendSellerReleaseFile(req, res, 'linux');
  }
  if (role === 'download' || isStoreLandingHost(role) || appQ === 'buyer') {
    const siteReleases = path.join(sitePublicDir, 'releases');
    const candidates = ['lanicenter-linux.deb', 'lanicenter.AppImage'];
    for (const name of candidates) {
      const abs = path.join(siteReleases, name);
      try {
        if (!fs.existsSync(abs)) continue;
        return sendApkRelease(
          res,
          fs.realpathSync(abs),
          name,
          name.endsWith('.deb')
            ? 'application/vnd.debian.binary-package'
            : 'application/octet-stream'
        );
      } catch {
        /* try next */
      }
    }
    return res.status(404).type('text/plain').send('Buyer Linux release not uploaded yet.');
  }
  return res.status(404).type('text/plain').send('Not Found');
});

/**
 * Ops release trees: binaries are never public (use /download/* or /dl/:sig).
 * Version manifests stay public so desktop/APK updaters can fall back when /api/health fails.
 */
app.use(['/staff/releases', '/seller/releases'], (req, res, next) => {
  const pathOnly = String(req.originalUrl || req.url || '')
    .split('?')[0]
    .toLowerCase();
  if (/\/(apk|desktop|app)-version\.json$/.test(pathOnly)) return next();
  return res.status(404).type('text/plain').send('Not Found');
});

app.get('/not-found', (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'api') {
    res.removeHeader('X-Lani-Surface');
    return res.status(404).type('text/plain').send('');
  }
  if (role === 'docs' || isStoreLandingHost(role) || role === 'download' || role === 'staff' || role === 'sellers' || role === 'any') {
    return sendHostNotFound(req, res);
  }
  return next();
});

app.get(['/login', '/signin'], async (req, res, next) => {
  // Buyer marketplace hosts serve storefront login.html (registered later in sitePageMap).
  const role = (req as any).hostRole;
  if (role === 'app' || isStoreLandingHost(role)) {
    if (req.path === '/signin') {
      const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
      return res.redirect(302, `/login${q}`);
    }
    return next();
  }
  // Retired ops hosts — no web login; send browsers to the download host.
  if (role === 'staff') {
    return redirectRetiredOpsHost(req, res, 'staff');
  }
  if (role === 'sellers') {
    return redirectRetiredOpsHost(req, res, 'sellers');
  }

  if (req.path === '/signin') {
    const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
    return res.redirect(302, `/login${q}`);
  }
  // Only DB-backed org session cookie counts for login bounce.
  if ((await readOrgSecuritySession(req))?.row) {
    const force = String(req.query.logout || req.query.reauth || '') === '1';
    if (force) {
      await clearOrgSessionCookie(res, req, readOrgSessionRawId(req));
    } else {
      const nextRaw = safeNextPath(req.query.next, '/');
      const lang = normalizeUiLang(res.locals.uiLang || 'ckb');
      const dest = shouldPrefixPanelPath(nextRaw)
        ? `/${lang}${nextRaw === '/' ? '' : nextRaw}`
        : nextRaw;
      return res.redirect(302, dest || `/${lang}`);
    }
  }
  // Local / legacy hosts: no seller website either.
  return redirectRetiredOpsHost(req, res, 'sellers');
});

// Legacy bookmarks → staff /login
app.get(['/login/staff', '/signin/staff'], (req, res) => {
  const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  return res.redirect(301, `/login${q}`);
});

const requirePlatformPageSession = async (req: express.Request, res: express.Response, next: express.NextFunction) => {
  const sess = readPlatformSession(req);
  if (sess?.u) {
    const user = await prisma.platformOperator.findUnique({
      where: { id: String(sess.u) },
      select: { email: true, role: true, isActive: true },
    });
    if (opsSessionAllowed(user)) return next();
  }
  const nextPath = encodeURIComponent(safeNextPath(req.originalUrl, '/downloads'));
  return res.redirect(302, `/login?next=${nextPath}`);
};

const redirectStaffPanelToDownloads = (_req: express.Request, res: express.Response) =>
  res.redirect(302, '/downloads');

app.get(['/staff', '/staff/'], (req, res, next) => {
  const role = (req as any).hostRole;
  // sellers.*: org web panel removed — send staff to downloads portal.
  if (role === 'sellers' || role === 'any') {
    return requireOrgPageSession(req, res, () => res.redirect(302, panelLangPrefix(res, '/downloads')));
  }
  if (role !== 'staff') return next();
  return requirePlatformPageSession(req, res, () => redirectStaffPanelToDownloads(req, res));
});

app.get(['/staff/sellers', '/staff/sellers/'], (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'any') {
    return res.redirect(302, '/not-found');
  }
  if (role !== 'staff') return next();
  return requirePlatformPageSession(req, res, () => redirectStaffPanelToDownloads(req, res));
});

app.get(
  [
    '/staff/dashboard',
    '/staff/dashboard/',
    '/staff/supporters',
    '/staff/supporters/',
    '/staff/search',
    '/staff/search/',
    '/staff/account',
    '/staff/account/',
    '/staff/owners',
    '/staff/owners/',
    '/staff/categories',
    '/staff/categories/',
    '/staff/security',
    '/staff/security/',
    '/staff/supplier-applications',
    '/staff/supplier-applications/'
  ],
  (req, res, next) => {
    const role = (req as any).hostRole;
    if (role === 'sellers' || role === 'any') {
      return res.redirect(302, '/not-found');
    }
    if (role !== 'staff') return next();
    return requirePlatformPageSession(req, res, () => redirectStaffPanelToDownloads(req, res));
  }
);

// sellers.*: /staff/<anything-else> → same-host not-found (only exact /staff is valid).
app.get('/staff/:rest', (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'staff') {
    return requirePlatformPageSession(req, res, () => redirectStaffPanelToDownloads(req, res));
  }
  if (role !== 'sellers' && role !== 'any') return next();
  if (String(req.params.rest || '') === 'new') {
    return requireOrgPageSession(req, res, () => res.redirect(302, panelLangPrefix(res, '/downloads')));
  }
  return res.redirect(302, '/not-found');
});

// Legacy platform URLs — same host only (staff console vs sellers org staff)
app.get(['/platform', '/platform/', '/platform/login'], (req, res) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'any') {
    if (req.path.endsWith('/login')) return res.redirect(301, '/login');
    return res.redirect(302, '/not-found');
  }
  if (req.path.endsWith('/login')) return res.redirect(301, '/login');
  return res.redirect(301, '/downloads');
});

// Locked media: /uploads requires HMAC signature (no open direct links)
app.use('/uploads', mediaFailLimiter, signedUploadsMiddleware);

// Direct APK URLs are not a download channel. Play and the SSO link /dl/:sig are.
app.use((req, res, next) => {
  if (/\.apk$/i.test(req.path)) {
    return res.status(404).type('text/plain').send('Not Found');
  }
  return next();
});

// Serve tenant admin static files from site root (/uploads handled above)
app.use(express.static(path.join(__dirname, '../public'), { index: false }));

// Legacy /admin bookmarks → new root paths
// Note: must NOT match `/admins` (startsWith('/admin') alone wrongly strips it to `s`).
app.use((req, res, next) => {
  const p = req.path;
  if (p !== '/admin' && !p.startsWith('/admin/')) return next();
  // Preserve method for API calls via internal rewrite
  if (p === '/admin/api' || p.startsWith('/admin/api/')) {
    req.url = req.url.replace(/^\/admin/, '') || '/';
    return next();
  }
  if (p === '/admin' || p === '/admin/') {
    return res.redirect(301, '/downloads');
  }
  const rest = p.slice('/admin'.length) || '/downloads';
  const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  return res.redirect(301, `${rest}${q}`);
});


// Transactional email HTML previews stay on this machine. The sample code is not a public page.
app.get('/email/preview/otp', (req, res) => {
  if (!isDirectLoopback(req)) return res.status(404).json({ error: 'Not found' });
  res.type('html').send(previewOtpHtml());
});
app.get('/email/preview/contact', (req, res) => {
  if (!isDirectLoopback(req)) return res.status(404).json({ error: 'Not found' });
  const lang = normalizeEmailLocale(String(req.query.lang || 'en'));
  res.type('html').send(previewContactHtml(lang));
});
app.get('/email/preview', (_req, res) => {
  res.redirect(302, '/email/index.html');
});
app.get(['/email', '/email/'], (_req, res) => {
  res.redirect(302, '/email/index.html');
});

// Health telemetry path
app.get('/api/health', apiLimiter, (req, res) => {
  const buyer = readPublishedAppVersion();
  const seller = readPublishedSellerAppVersion();
  const admin = readPublishedAdminAppVersion();
  const buyerDesktop = readPublishedBuyerDesktopVersion();
  const sellerDesktop = readPublishedSellerDesktopVersion();
  const adminDesktop = readPublishedAdminDesktopVersion();
  const dlHost = downloadPublicOrigin();

  const buyerMin =
    (ENV.MIN_APP_VERSION || '').trim() ||
    (buyer?.forceUpdate ? buyer.version : '') ||
    null;
  // Soft target = newer of ENV vs published, but never above the hosted APK
  // (ENV set higher than published caused an endless “update” loop).
  const publishedSoft = !buyer?.forceUpdate ? buyer?.version || null : null;
  const buyerSoftRaw =
    maxAppVersion(ENV.SOFT_MIN_APP_VERSION, publishedSoft) || null;
  const buyerSoft =
    publishedSoft &&
    buyerSoftRaw &&
    compareAppVersions(buyerSoftRaw, publishedSoft) > 0
      ? publishedSoft
      : buyerSoftRaw;

  // Public install destinations — Play Store only (no APK URLs on the website).
  const buyerAndroid =
    ENV.PLAY_STORE_URL || PLAY_APPS.buyer.storeUrl;
  const buyerWindows = joinPublicDownload(dlHost, 'download/windows?app=buyer');
  const buyerLinux = joinPublicDownload(dlHost, 'download/linux?app=buyer');

  // Seller/admin: short-lived /dl SSO for desktop/self-update; Android → Play Store.
  const sellerAndroid = PLAY_APPS.supplier.storeUrl;
  const sellerWindows = mintSelfUpdateAbsoluteUrl('SUPPLIER', 'windows').url;
  const sellerLinux = mintSelfUpdateAbsoluteUrl('SUPPLIER', 'linux').url;

  const adminAndroid = PLAY_APPS.admin.storeUrl;
  const adminWindows = mintSelfUpdateAbsoluteUrl('ADMIN', 'windows').url;
  const adminLinux = mintSelfUpdateAbsoluteUrl('ADMIN', 'linux').url;

  // Soft targets: per-artifact so APK and desktop never cross-force each other.
  const sellerApkSoft =
    !seller?.forceUpdate && seller?.version ? seller.version : null;
  const sellerDesktopSoft =
    !sellerDesktop?.forceUpdate && sellerDesktop?.version
      ? sellerDesktop.version
      : null;
  const adminApkSoft =
    !admin?.forceUpdate && admin?.version ? admin.version : null;
  const adminDesktopSoft =
    !adminDesktop?.forceUpdate && adminDesktop?.version
      ? adminDesktop.version
      : null;
  const sellerApkMin = seller?.forceUpdate ? seller.version : null;
  const sellerDesktopMin = sellerDesktop?.forceUpdate
    ? sellerDesktop.version
    : null;
  const adminApkMin = admin?.forceUpdate ? admin.version : null;
  const adminDesktopMin = adminDesktop?.forceUpdate
    ? adminDesktop.version
    : null;
  const sellerPublished =
    maxAppVersion(seller?.version, sellerDesktop?.version) || null;
  const adminPublished =
    maxAppVersion(admin?.version, adminDesktop?.version) || null;
  // Legacy merged soft (clamped by clients to platform published).
  const sellerSoft =
    maxAppVersion(sellerApkSoft, sellerDesktopSoft) || null;
  const adminSoft = maxAppVersion(adminApkSoft, adminDesktopSoft) || null;

  res.status(200).json({
    status: 'online',
    side: ENV.LANI_SIDE,
    timezoneLocked: process.env.TZ || 'Asia/Baghdad',
    timestamp: new Date().toISOString(),
    // Buyer (storefront) — also on /api/storefront/health
    minAppVersion: buyerMin,
    softMinAppVersion: buyerSoft,
    publishedAppVersion: buyer?.version || buyerDesktop?.version || null,
    apkDownloadUrl: buyerAndroid,
    windowsDownloadUrl: buyerWindows,
    linuxDownloadUrl: buyerLinux,
    // Supplier staff app — APK min/soft preferred for Android clients
    sellerMinAppVersion: sellerApkMin,
    sellerApkMinAppVersion: sellerApkMin,
    sellerDesktopMinAppVersion: sellerDesktopMin,
    sellerSoftMinAppVersion: sellerSoft,
    sellerApkSoftMinAppVersion: sellerApkSoft,
    sellerDesktopSoftMinAppVersion: sellerDesktopSoft,
    sellerPublishedAppVersion: sellerPublished,
    sellerApkPublishedVersion: seller?.version || null,
    sellerDesktopPublishedVersion: sellerDesktop?.version || null,
    sellerApkDownloadUrl: sellerAndroid,
    sellerWindowsDownloadUrl: sellerWindows,
    sellerLinuxDownloadUrl: sellerLinux,
    // Platform ops (admin) app
    adminMinAppVersion: adminApkMin,
    adminApkMinAppVersion: adminApkMin,
    adminDesktopMinAppVersion: adminDesktopMin,
    adminSoftMinAppVersion: adminSoft,
    adminApkSoftMinAppVersion: adminApkSoft,
    adminDesktopSoftMinAppVersion: adminDesktopSoft,
    adminPublishedAppVersion: adminPublished,
    adminApkPublishedVersion: admin?.version || null,
    adminDesktopPublishedVersion: adminDesktop?.version || null,
    adminApkDownloadUrl: adminAndroid,
    adminWindowsDownloadUrl: adminWindows,
    adminLinuxDownloadUrl: adminLinux,
    // Structured downloads (preferred by new updaters)
    downloads: {
      buyer: { android: buyerAndroid, windows: buyerWindows, linux: buyerLinux },
      seller: { android: sellerAndroid, windows: sellerWindows, linux: sellerLinux },
      admin: { android: adminAndroid, windows: adminWindows, linux: adminLinux }
    }
  });
});

const AUDIT_SECRET_KEY = /password|passwd|otp|pin|secret|token|authorization|debugcode|apikey|api_key|cookie/i;

/** Drop credentials and one-time codes before an audit row is stored. */
function redactAuditBody(body: unknown): Record<string, unknown> | undefined {
  if (!body || typeof body !== 'object' || Array.isArray(body)) return undefined;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(body as Record<string, unknown>)) {
    if (key === 'image' || AUDIT_SECRET_KEY.test(key)) continue;
    out[key] = value;
  }
  return out;
}

// Setup Audit Logging Middleware
const requestLogger = async (req: express.Request, res: express.Response, next: express.NextFunction) => {
  // Skip audit writes on reads — each create is a remote Neon round-trip.
  if (req.method === 'GET' || req.method === 'HEAD' || req.method === 'OPTIONS') {
    return next();
  }

  const originalJson = res.json;

  res.json = function (body) {
    res.json = originalJson;
    const user = (req as any).user;
    if (user && user.id && !req.path.includes('/api/logs') && !String(user.id).startsWith('api-key:')) {
      const ip = clientIp(req) || '127.0.0.1';
      void (async () => {
        try {
          const geo = await lookupIp(ip);
          await (prisma as any).auditLog.create({
            data: {
              sellerStaffId: user.id,
              action: `${req.method} ${req.path}`,
              metadata: {
                statusCode: res.statusCode,
                query: req.query,
                body: req.method === 'POST' ? redactAuditBody(req.body) : undefined,
                ...geoToMetadata(geo)
              },
              ipAddress: geo.ip || ip
            }
          });
        } catch (err: any) {
          console.error('Logging telemetry failed:', err);
        }
      })();
    }
    return res.json(body);
  };
  next();
};

app.use(requestLogger);

type DevUserContext = { id: string; role: string; sellerId: string };
let cachedDevUser: { value: DevUserContext; expiresAt: number } | null = null;
const DEV_USER_CACHE_TTL_MS = 5 * 60_000;

const resolveDevUserContext = async (): Promise<DevUserContext> => {
  if (cachedDevUser && cachedDevUser.expiresAt > Date.now()) {
    return cachedDevUser.value;
  }

  const user = await prisma.sellerStaff.findFirst({
    where: { role: 'SUPER_ADMIN' },
    orderBy: { createdAt: 'asc' }
  });

  if (!user) {
    throw new Error(
      'No store owner found. Create one with: npm run create-owner -- --email you@example.com --password "..."'
    );
  }
  if (!user.sellerId) {
    throw new Error('Store owner has no sellerId. Fix the user record before using dev bypass.');
  }

  const value: DevUserContext = {
    id: user.id,
    role: user.role,
    sellerId: user.sellerId
  };
  cachedDevUser = { value, expiresAt: Date.now() + DEV_USER_CACHE_TTL_MS };
  return value;
};

const devBypassAuth = async (req: express.Request, res: express.Response, next: express.NextFunction) => {
  try {
    (req as any).user = await resolveDevUserContext();
    next();
  } catch (err: any) {
    const detail = process.env.NODE_ENV === 'production' ? 'Authorization failed' : (err?.message || 'Failed to resolve dev auth context');
    res.status(500).json({ error: detail });
  }
};

const attachUserFromSession = async (req: express.Request) => {
  // Modern revocable session only (__Host-lani_sess / lani_sess).
  // Unsigned / client-forged session packs are refused.
  const live = await readOrgSecuritySession(req);
  if (!live?.row?.sellerStaffId) return false;

  const dbUser = await prisma.sellerStaff.findUnique({
    where: { id: String(live.row.sellerStaffId) },
    select: {
      id: true,
      role: true,
      email: true,
      sellerId: true,
      isActive: true,
      status: true,
      phoneVerified: true,
      passwordHash: true,
      mfaEnabled: true,
      mfaRequiredAfter: true
    }
  });
  if (!dbUser || !dbUser.isActive || dbUser.status === 'REMOVED' || dbUser.status === 'PERM_BANNED') {
    return false;
  }
  if (dbUser.status === 'TEMP_BANNED') return false;
  if (!dbUser.sellerId) return false;

  (req as any).user = {
    id: dbUser.id,
    role: dbUser.role,
    email: dbUser.email || '',
    sellerId: dbUser.sellerId,
    phoneVerified: Boolean(dbUser.phoneVerified),
    sessionId: live.rawId,
    securitySessionId: live.row.id
  };
  (req as any).securitySession = live;
  return true;
};

/** Verify Bearer JWT signature only, then resolve role from DB (avoids stale claim 403s). */
const attachUserFromBearer = (req: express.Request, _res: express.Response) =>
  new Promise<boolean>((resolve) => {
    const authHeader = String(req.headers.authorization || '');
    if (!authHeader.startsWith('Bearer ')) return resolve(false);
    const token = authHeader.slice(7).trim();
    if (!token) return resolve(false);

    const decodedHeader: any = jwt.decode(token, { complete: true });
    const alg = String(decodedHeader?.header?.alg || '');
    if (!alg.startsWith('HS')) {
      // Non-local tokens still go through the existing role middleware path.
      return resolve(false);
    }

    jwt.verify(
      token,
      ENV.JWT_SECRET,
      { algorithms: ['HS256'] },
      async (err, decoded: any) => {
        if (err || !decoded) return resolve(false);
        const uid = String(decoded.userId || decoded.sub || '');
        if (!uid) return resolve(false);
        try {
          const dbUser = await prisma.sellerStaff.findUnique({
            where: { id: uid },
            select: {
              id: true,
              role: true,
              email: true,
              sellerId: true,
              isActive: true,
              status: true,
              phoneVerified: true,
              passwordHash: true
            }
          });
          if (!dbUser || !dbUser.isActive || dbUser.status === 'REMOVED' || dbUser.status === 'PERM_BANNED') {
            return resolve(false);
          }
          if (dbUser.status === 'TEMP_BANNED') {
            return resolve(false);
          }
          if (!dbUser.sellerId) return resolve(false);
          // JWT pwd stamp: reject tokens issued before password change (or pre-stamp tokens).
          if (!decoded.pwd || decoded.pwd !== passwordSessionStamp(String(dbUser.passwordHash || ''))) {
            return resolve(false);
          }
          // Session-bound JWT only (revocable). Sid-less / stolen localStorage tokens fail.
          const sid = String(decoded.sid || '').trim();
          if (!sid) return resolve(false);
          const live = await findLiveSessionByRawId(sid);
          if (!live || live.sellerStaffId !== dbUser.id) return resolve(false);
          (req as any).securitySession = { rawId: sid, row: live };
          (req as any).user = {
            id: dbUser.id,
            role: dbUser.role,
            email: dbUser.email || '',
            sellerId: dbUser.sellerId,
            phoneVerified: Boolean(dbUser.phoneVerified),
            sessionId: sid
          };
          resolve(true);
        } catch {
          resolve(false);
        }
      }
    );
  });

const finishSellerAuth = (
  req: express.Request,
  res: express.Response,
  next: express.NextFunction,
  allowedRoles: string[]
) => {
  stripClientTenantOverrides(req, res, () => {
    const role = (req as any).user?.role;
    if (!allowedRoles.includes(role)) {
      return res.status(403).json({ error: 'RBAC Access Denied.', errorKey: 'err_rbac_denied' });
    }
    // Seller panel is multi-tenant: every staff user must be bound to one org.
    return requireSellerTenant(req, res, next);
  });
};

const adminAuthorize = (allowedRoles: string[]) => {
  return async (req: express.Request, res: express.Response, next: express.NextFunction) => {
    try {
      const hadBearer = /^Bearer\s+\S+/i.test(String(req.headers.authorization || ''));
      const hadQueryTok = Boolean(String((req.query as any)?.access_token || '').trim());

      // Browser / spoofed clients: refuse JWT + access_token bypasses. Cookie session only.
      if (isSellerBrowserClient(req)) {
        if (hadBearer || hadQueryTok) {
          res.setHeader('Cache-Control', 'no-store');
          return res.status(401).json(browserTokenRejectedBody());
        }
        stripBrowserTokenBypass(req);
        if (await attachUserFromSession(req)) {
          return finishSellerAuth(req, res, next, allowedRoles);
        }
        return res.status(401).json({ error: 'Authentication required.', errorKey: 'err_auth_required' });
      }

      // Flutter native app: cookie session preferred, then session-bound Bearer JWT.
      if (await attachUserFromSession(req)) {
        return finishSellerAuth(req, res, next, allowedRoles);
      }

      if (await attachUserFromBearer(req, res)) {
        return finishSellerAuth(req, res, next, allowedRoles);
      }

      // Loopback work side only. A forwarded header cannot turn a remote caller into this machine.
      if (
        process.env.NODE_ENV === 'production' ||
        process.env.LANI_SIDE !== 'work' ||
        !isDirectLoopback(req) ||
        isSellerFlutterClient(req)
      ) {
        return res.status(401).json({ error: 'Authentication required.', errorKey: 'err_auth_required' });
      }

      return devBypassAuth(req, res, () => finishSellerAuth(req, res, next, allowedRoles));
    } catch (err: any) {
      const detail = process.env.NODE_ENV === 'production' ? 'Authorization failed' : (err?.message || 'Authorization failed');
      return res.status(500).json({ error: detail });
    }
  };
};

// Public org signup disabled — private business sign-in only
app.post('/api/auth/register-org', (_req, res) => {
  res.status(403).json({ error: 'Sign up is disabled', errorKey: 'err_signup_disabled' });
});

/** Shared rate limit for security audit scan mutations (platform + legacy seller). */
const securityAuditLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 25,
  standardHeaders: true,
  legacyHeaders: false,
  // Prefer authenticated actor so Cloudflare edge IP is not a shared bucket for all sellers.
  keyGenerator: (req) => {
    const u = (req as any).user;
    if (u?.id) return `sec-audit:user:${String(u.id)}`;
    if (u?.sellerId) return `sec-audit:seller:${String(u.sellerId)}`;
    return `sec-audit:ip:${String(req.ip || 'unknown')}`;
  },
  validate: false,
  message: { error: 'Too many security scans. Try again later.', errorKey: 'err_security_rate' }
});

// Marketplace platform operators (PlatformOperator) — separate from seller staff / buyers
app.post('/api/platform/login', authLimiter, PlatformController.login);
app.post('/api/platform/auth/send-login-otp', authLimiter, PlatformController.sendLoginOtp);
app.post('/api/platform/auth/verify-login-otp', authLimiter, PlatformController.verifyLoginOtp);
app.post('/api/platform/auth/verify-login-mfa', authLimiter, PlatformController.verifyLoginMfa);
app.post('/api/platform/auth/send-signup-otp', authLimiter, PlatformController.sendSignupOtp);
app.post('/api/platform/logout', PlatformController.logout);
app.get('/api/platform/remote-config', platformAuthorize, getRemoteConfig);
app.put('/api/platform/remote-config', platformAuthorize, saveRemoteConfig);
app.get('/api/platform/me', platformAuthorize, PlatformController.me);
app.post('/api/platform/push-token', platformAuthorize, registerPlatformPushToken);
app.delete('/api/platform/push-token', platformAuthorize, unregisterPlatformPushToken);
app.get('/api/platform/people', platformAuthorize, lookupPerson);
app.post('/api/platform/people/notify', platformAuthorize, sendPersonNote);
app.post('/api/platform/people/device-ban', platformAuthorize, banPersonDevices);
app.post('/api/platform/people/profile', platformAuthorize, PlatformOpsController.updatePersonProfile);
app.post('/api/device/attest', authLimiter, attestDevice);
app.post('/api/device/distribution', authLimiter, issueDistribution);
app.post('/api/platform/orders/:id/not-received', platformAuthorize, flagNotReceived);
app.post('/api/platform/change-password', platformAuthorize, PlatformController.changePassword);
app.get('/api/platform/dashboard', platformAuthorize, PlatformController.dashboard);
app.get('/api/platform/funnel/summary', platformAuthorize, FunnelEventsController.summary);
app.get('/api/platform/funnel/leak-report', platformAuthorize, FunnelEventsController.leakReport);
app.get('/api/platform/lead-magnets/summary', platformAuthorize, LeadMagnetController.summary);
app.get('/api/platform/search', platformAuthorize, PlatformController.search);
app.get('/api/platform/audit-logs', platformAuthorize, PlatformController.auditLogs);
app.get('/api/platform/services/health', platformAuthorize, OpsServicesController.health);
app.get('/api/platform/services/events', platformAuthorize, OpsServicesController.listEvents);
app.post('/api/platform/services/otp/resend', platformAuthorize, OpsServicesController.resendOtp);
app.post('/api/platform/services/abuse/reset', platformAuthorize, OpsServicesController.resetAbuse);
app.get('/api/platform/ops-tickets', platformAuthorize, OpsServicesController.listTickets);
app.post('/api/platform/ops-tickets', platformAuthorize, OpsServicesController.createTicket);
app.patch('/api/platform/ops-tickets/:id', platformAuthorize, OpsServicesController.patchTicket);
app.get('/api/platform/support-desk/invites', platformAuthorize, listSupportDeskInvites);
app.post('/api/platform/support-desk/invites', platformAuthorize, createSupportDeskInvite);
app.post(
  '/api/platform/support-desk/invites/:id/revoke',
  platformAuthorize,
  revokeSupportDeskInvite
);
app.get('/api/platform/install-invites', platformAuthorize, listInstallInvites);
app.post('/api/platform/install-invites', platformAuthorize, createInstallInvite);
app.post(
  '/api/platform/self-update-link',
  platformAuthorize,
  mintSelfUpdateLinkForAudience('ADMIN')
);
app.post(
  '/api/platform/install-invites/:id/revoke',
  platformAuthorize,
  revokeInstallInvite
);
app.get('/api/platform/organizations', platformAuthorize, PlatformController.listOrganizations);
app.post('/api/platform/organizations', platformAuthorize, PlatformController.createOrganization);
app.get('/api/platform/organizations/:id', platformAuthorize, PlatformController.getOrganization);
app.patch('/api/platform/organizations/:id', platformAuthorize, PlatformController.updateOrganization);
app.post('/api/platform/organizations/:id/owners', platformAuthorize, PlatformController.createStoreOwner);
app.post('/api/platform/organizations/:id/active', platformAuthorize, PlatformController.setOrganizationActive);
app.get('/api/platform/owners', platformAuthorize, PlatformController.listOwners);

// Platform-owned category taxonomy (shared by all suppliers; product isolation stays on sellerId)
app.get('/api/platform/categories', platformAuthorize, PlatformCategoriesController.list);
app.post('/api/platform/categories', platformAuthorize, PlatformCategoriesController.create);
app.post('/api/platform/categories/translate', platformAuthorize, PlatformCategoriesController.translate);
app.post('/api/platform/categories/seed-standard', platformAuthorize, PlatformCategoriesController.seedStandard);
app.put('/api/platform/categories/:id', platformAuthorize, PlatformCategoriesController.update);
app.delete('/api/platform/categories/:id', platformAuthorize, PlatformCategoriesController.remove);
app.get('/api/platform/categories/:id/attributes', platformAuthorize, PlatformCategoriesController.listAttributes);
app.post('/api/platform/categories/:id/attributes', platformAuthorize, PlatformCategoriesController.createAttribute);
app.put('/api/platform/categories/:id/attributes/:attrId', platformAuthorize, PlatformCategoriesController.updateAttribute);
app.delete('/api/platform/categories/:id/attributes/:attrId', platformAuthorize, PlatformCategoriesController.deleteAttribute);
app.post('/api/platform/owners', platformAuthorize, PlatformController.createOwner);
app.patch('/api/platform/owners/:id', platformAuthorize, PlatformController.updateOwner);
app.post('/api/platform/owners/:id/active', platformAuthorize, PlatformController.setOwnerActive);
app.post('/api/platform/owners/:id/reset-password', platformAuthorize, PlatformController.resetOwnerPassword);

// Platform finance (settlements / payouts / ledger)
  app.get('/api/platform/organizations/:id/finance', platformAuthorize, PlatformFinanceController.organizationFinance);
  app.get('/api/platform/organizations/:id/risk', platformAuthorize, PlatformOpsController.sellerRisk);
  app.get('/api/platform/organizations/:id/ops-summary', platformAuthorize, PlatformOpsController.organizationOpsSummary);
  app.get('/api/platform/organizations/:id/store-settings', platformAuthorize, PlatformOpsController.organizationStoreSettings);
  app.post('/api/platform/organizations/:id/store-settings', platformAuthorize, PlatformOpsController.updateStoreSettings);
  app.get('/api/platform/organizations/:id/tenant-audit', platformAuthorize, PlatformOpsController.organizationTenantAudit);
app.get('/api/platform/finance/summary', platformAuthorize, PlatformFinanceController.financeSummary);
app.get('/api/platform/settlements', platformAuthorize, PlatformFinanceController.listSettlements);
app.post('/api/platform/settlements/bulk-release', platformAuthorize, PlatformFinanceController.bulkReleaseSettlements);
app.post('/api/platform/settlements/:id/release', platformAuthorize, PlatformFinanceController.releaseSettlementById);
app.get('/api/platform/payouts', platformAuthorize, PlatformFinanceController.listPayouts);
app.post('/api/platform/payouts', platformAuthorize, PlatformFinanceController.createPayout);
app.post('/api/platform/payouts/:id/mark-paid', platformAuthorize, PlatformFinanceController.markPayoutPaid);
app.get('/api/platform/ledger', platformAuthorize, PlatformFinanceController.listLedger);
app.get('/api/platform/bank', platformAuthorize, WalletController.bank);
app.post('/api/platform/bank/adjust', platformAuthorize, WalletController.adjust);

// Platform ops control tower
app.get('/api/platform/orders', platformAuthorize, PlatformOpsController.listOrders);
app.get('/api/platform/orders/:id', platformAuthorize, PlatformOpsController.getOrder);
app.post('/api/platform/orders/:id/action', platformAuthorize, PlatformOpsController.orderAction);
app.get('/api/platform/buyers', platformAuthorize, PlatformOpsController.listBuyers);
app.get('/api/platform/buyers/:id', platformAuthorize, PlatformOpsController.getBuyer);
app.post('/api/platform/buyers/:id/active', platformAuthorize, PlatformOpsController.setBuyerActive);
app.get('/api/platform/queues', platformAuthorize, PlatformOpsController.queues);
app.get('/api/platform/inquiries', platformAuthorize, PlatformOpsController.listInquiries);
app.get('/api/platform/products', platformAuthorize, PlatformOpsController.listProducts);
app.post('/api/platform/products/:id/hide', platformAuthorize, PlatformOpsController.hideProduct);
app.get('/api/platform/dropship/products', platformAuthorize, PlatformOpsController.listDropshipProducts);
app.post('/api/platform/dropship/products', platformAuthorize, PlatformOpsController.createDropshipProduct);
app.put('/api/platform/dropship/products/:id', platformAuthorize, PlatformOpsController.updateDropshipProduct);
app.post('/api/platform/dropship/import', platformAuthorize, PlatformOpsController.importDropshipDraft);
app.post('/api/platform/dropship/import-ai', platformAuthorize, PlatformOpsController.importDropshipAi);
app.post('/api/platform/dropship/explore', platformAuthorize, PlatformOpsController.exploreDropship);
app.post('/api/platform/dropship/add-from-url', platformAuthorize, PlatformOpsController.addDropshipFromUrl);
app.get('/api/platform/dropship/jobs', platformAuthorize, PlatformOpsController.listDropshipJobs);
app.post('/api/platform/dropship/jobs/:id/retry', platformAuthorize, PlatformOpsController.retryDropshipJob);
app.post('/api/platform/dropship/process', platformAuthorize, PlatformOpsController.processDropshipQueueNow);
app.post('/api/platform/dropship/repair-titles-bulk', platformAuthorize, PlatformOpsController.repairDropshipTitlesBulk);
app.get('/api/platform/settings', platformAuthorize, PlatformOpsController.getSettings);
app.post('/api/platform/settings', platformAuthorize, PlatformOpsController.saveSettings);
app.get('/api/platform/health-ops', platformAuthorize, PlatformOpsController.healthOps);
app.get('/api/platform/audit-logs/export', platformAuthorize, PlatformOpsController.exportAuditLogs);
app.post('/api/platform/supplier-applications/:id/provision', platformAuthorize, PlatformOpsController.provisionFromApplication);
app.post('/api/platform/totp/setup', platformAuthorize, PlatformController.totpSetup);
app.post('/api/platform/totp/confirm', platformAuthorize, PlatformController.totpConfirm);
app.post('/api/platform/totp/disable', platformAuthorize, PlatformController.totpDisable);

/** Platform (marketplace admin) security audit — not seller-tenant scoped. */
app.post(
  '/api/platform/security-audit/url',
  platformAuthorize,
  securityAuditLimiter,
  PlatformSecurityAuditController.scanUrl
);
app.post(
  '/api/platform/security-audit/self',
  platformAuthorize,
  securityAuditLimiter,
  PlatformSecurityAuditController.scanSelf
);
app.get('/api/platform/security-audit/targets', platformAuthorize, PlatformSecurityAuditController.targets);
app.get('/api/platform/security-audit/schedule', platformAuthorize, PlatformSecurityAuditController.getSchedule);
app.post('/api/platform/security-audit/schedule', platformAuthorize, PlatformSecurityAuditController.saveSchedule);
app.get('/api/platform/security-audit/history', platformAuthorize, PlatformSecurityAuditController.history);
app.get('/api/platform/security-audit/jobs/:id', platformAuthorize, PlatformSecurityAuditController.jobStatus);
app.get('/api/platform/security-audit/:id/diff', platformAuthorize, PlatformSecurityAuditController.diff);
app.get('/api/platform/security-audit/:id/pdf', platformAuthorize, PlatformSecurityAuditController.pdf);
app.post(
  '/api/platform/security-audit/:id/rescan',
  platformAuthorize,
  securityAuditLimiter,
  PlatformSecurityAuditController.rescan
);
app.get('/api/platform/security-audit/:id', platformAuthorize, PlatformSecurityAuditController.getOne);
app.delete('/api/platform/security-audit/:id', platformAuthorize, PlatformSecurityAuditController.remove);

app.post('/api/auth/send-otp', authLimiter, AuthController.sendOtp);
app.post('/api/auth/verify-otp', authLimiter, AuthController.verifyOtp);
app.get('/api/auth/verifyspeed-config', AuthController.verifySpeedConfig);
app.post('/api/auth/phone-verify/complete', authLimiter, AuthController.completePhoneVerify);
app.post(
  '/api/auth/request-staff-phone-verify',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  AuthController.requestStaffPhoneVerify
);
// Password / passkey / 2FA verify: no IP rate limit (account lockout disabled for password login).
// Phone OTP sends keep authLimiter below.
app.post('/api/auth/login-pass', AuthController.loginWithPassword);
// Same account-lockout model as login-pass (no IP authLimiter).
app.post('/api/auth/pos-login', AuthController.loginForPos);
// Nest POS JWT refresh — secret header only (not public).
app.post(
  '/api/internal/pos-entitlement',
  AuthController.checkPosEntitlementInternal
);
app.post('/api/auth/2fa/send-phone', authLimiter, AuthController.send2faPhone);
app.post('/api/auth/2fa/send-email', emailSendLimiter, AuthController.send2faEmail);
app.post('/api/auth/2fa/verify', authLimiter, AuthController.verify2fa);
app.post('/api/auth/passkey/login/options', AuthController.passkeyLoginOptions);
app.post('/api/auth/passkey/login/verify', AuthController.passkeyLoginVerify);
app.post('/api/auth/passkey/register/options', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.passkeyRegisterOptions);
app.post('/api/auth/passkey/register/verify', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.passkeyRegisterVerify);
app.get('/api/auth/passkeys', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.listPasskeys);
app.delete('/api/auth/passkeys/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.deletePasskey);
app.post('/api/auth/totp/setup', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.totpSetupBegin);
app.post('/api/auth/totp/confirm', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.totpSetupConfirm);
app.post('/api/auth/totp/disable', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.totpDisable);
app.post('/api/auth/logout', AuthController.logout);
app.get('/api/auth/me', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.me);
app.post('/api/auth/stores/switch', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.switchStore);
app.get('/api/auth/csrf', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), issueCsrfForSession);
app.post(
  '/api/auth/self-update-link',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']),
  mintSelfUpdateLinkForAudience('SUPPLIER')
);
app.post('/api/auth/update-account', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.updateAccount);
app.post('/api/auth/change-password', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.changePassword);
app.post('/api/auth/request-phone-change', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.requestPhoneChange);
app.post('/api/auth/request-enable-2fa', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.requestEnable2FA);
app.post('/api/auth/confirm-enable-2fa', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.confirmEnable2FA);
app.post('/api/auth/disable-2fa', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.disable2FA);
app.get('/api/auth/sessions', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.listLoginSessions);
app.post('/api/auth/revoke-other-sessions', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.revokeOtherSessions);
// New-device verification is part of the (pre-session) login flow.
app.post('/api/auth/device/verify', authLimiter, AuthController.verifyDevice);
app.post('/api/auth/device/resend', authLimiter, AuthController.resendDeviceCode);
// Trusted-device management (authenticated).
app.get('/api/auth/devices', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.listDevices);
app.delete('/api/auth/devices/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AuthController.revokeDevice);

const staffAll = ['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT'] as const;
app.post('/api/auth/push-token', adminAuthorize([...staffAll]), SellerOpsController.registerPushToken);
app.delete('/api/auth/push-token', adminAuthorize([...staffAll]), SellerOpsController.unregisterPushToken);
app.get('/api/auth/push-config', adminAuthorize([...staffAll]), SellerOpsController.pushConfig);
app.get('/api/auth/notif-prefs', adminAuthorize([...staffAll]), SellerOpsController.getNotifPrefs);
app.post('/api/auth/notif-prefs', adminAuthorize([...staffAll]), SellerOpsController.updateNotifPrefs);
app.get('/api/notifications', adminAuthorize([...staffAll]), SellerOpsController.listNotifications);
app.post('/api/notifications', adminAuthorize([...staffAll]), SellerOpsController.createNotification);
app.get('/api/notifications/unread-count', adminAuthorize([...staffAll]), SellerOpsController.unreadCount);
app.post('/api/notifications/:id/read', adminAuthorize([...staffAll]), SellerOpsController.markNotificationRead);
app.post('/api/notifications/read-all', adminAuthorize([...staffAll]), SellerOpsController.markAllNotificationsRead);
app.post('/api/notifications/clear', adminAuthorize([...staffAll]), SellerOpsController.clearNotifications);
app.get('/api/reports/sales', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.salesReport);
app.get('/api/reports/top-products', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.topProductsReport);
app.get('/api/reports/status-breakdown', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']), SellerOpsController.statusBreakdown);
app.get('/api/reports/product-insights', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.productInsights);
app.get('/api/reports/today', adminAuthorize([...staffAll]), SellerOpsController.todayReport);
app.get('/api/accounting/summary', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.accountingSummary);
app.get('/api/accounting/ledger', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.accountingLedger);
app.get('/api/accounting/payouts', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.listPayouts);
app.post('/api/accounting/payouts', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, SellerOpsController.createPayout);
// Flutter supplier app uses /api/earnings/* (same handlers as /api/accounting/*).
app.get('/api/earnings/summary', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.accountingSummary);
app.get('/api/earnings/ledger', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.accountingLedger);
app.get('/api/earnings/settlements', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.listSettlements);
app.post('/api/earnings/topup', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), WalletController.sellerTopup);
app.get('/api/earnings/topup/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), WalletController.sellerTopupStatus);
app.get('/api/accounting/settlements', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.listSettlements);

// Seller paid promotions / badges
app.get('/api/seller/promotions/catalog', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), PromotionsController.sellerCatalog);
app.get('/api/seller/promotions/status', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), PromotionsController.sellerPaidStatus);
app.get('/api/seller/promotions', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), PromotionsController.listMine);
app.get('/api/seller/promotions/purchases/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), PromotionsController.getSellerPurchase);
app.post(
  '/api/seller/promotions/purchases/:id/qi/charge',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  PromotionsController.qiCharge
);
app.post('/api/seller/promotions/quote', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, PromotionsController.quote);
app.post('/api/seller/promotions/purchase', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, PromotionsController.purchase);
app.post('/api/seller/promotions/badge', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, PromotionsController.buyBadge);
// Supplier↔customer order chat removed.
app.get('/api/orders/:id/messages', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), (_req, res) => {
  res.status(410).json({ error: 'Order messaging is disabled.', errorKey: 'err_chat_disabled' });
});
app.post('/api/orders/:id/messages', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), (_req, res) => {
  res.status(410).json({ error: 'Order messaging is disabled.', errorKey: 'err_chat_disabled' });
});
app.get('/api/seller-reviews', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.listSellerReviews);
app.get('/api/audit-logs', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SellerOpsController.listAuditLogs);

/** Legacy seller-scoped security audit APIs (kept for compatibility; UI lives in platform admin). */
app.post(
  '/api/security-audit/url',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  securityAuditLimiter,
  SecurityAuditController.scanUrl
);
app.post(
  '/api/security-audit/self',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  securityAuditLimiter,
  SecurityAuditController.scanSelf
);
app.get('/api/security-audit/targets', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.targets);
app.get('/api/security-audit/history', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.history);
app.get('/api/security-audit/jobs/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.jobStatus);
app.get('/api/security-audit/:id/diff', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.diff);
app.get('/api/security-audit/:id/pdf', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.pdf);
app.post(
  '/api/security-audit/:id/rescan',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  securityAuditLimiter,
  SecurityAuditController.rescan
);
app.get('/api/security-audit/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.getOne);
app.delete('/api/security-audit/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), SecurityAuditController.remove);

// API Keys Gateway
app.get('/api/auth/keys', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AuthController.listApiKeys);
app.post('/api/auth/keys', adminAuthorize(['SUPER_ADMIN']), AuthController.generateApiKey);
app.delete('/api/auth/keys/:id', adminAuthorize(['SUPER_ADMIN']), AuthController.deleteApiKey);

// Categories Boards
app.get('/api/categories', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), AdminController.listCategories);
app.post('/api/categories', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.write'), AdminController.createCategory);
app.post('/api/categories/seed-standard', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.write'), AdminController.seedStandardCategories);
app.put('/api/categories/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.write'), AdminController.updateCategory);
app.delete('/api/categories/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.delete'), AdminController.deleteCategory);
app.get('/api/categories/:id/attributes', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), AdminController.listCategoryAttributes);
app.post('/api/categories/:id/attributes', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.write'), AdminController.createCategoryAttribute);
app.put('/api/categories/:id/attributes/:attrId', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.write'), AdminController.updateCategoryAttribute);
app.delete('/api/categories/:id/attributes/:attrId', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('categories.delete'), AdminController.deleteCategoryAttribute);

// Telemetry Audit Logs
app.get('/api/logs', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.listLogs);

app.get('/api/dashboard', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AdminController.getDashboard);
app.get(
  '/api/live',
  // Cookie session only for browsers (EventSource sends cookies). No access_token query bypass.
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']),
  (req, res) => {
    // Headers are set inside subscribeLive — do not set them here or SSE will crash
    // with ERR_HTTP_HEADERS_SENT and take down the whole API process.
    const sellerId = (req as any).user?.sellerId || null;
    import('./services/liveBus.js')
      .then(({ subscribeLive }) => {
        subscribeLive(res, sellerId);
      })
      .catch((err) => {
        console.error('[live] subscribe failed', err);
        if (!res.headersSent) {
          res.status(500).json({ error: 'Live stream unavailable' });
        }
      });
  }
);
app.get('/api/products', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), AdminController.listProducts);
app.get('/api/products/low-stock', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), AdminController.listLowStock);
app.get('/api/colors', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']), AdminController.listColors);
app.post('/api/products', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.createProduct);
app.put('/api/products/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.updateProduct);
app.post('/api/products/import', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.importProducts);
app.post('/api/products/localize-missing', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.localizeMissingProducts);
app.post('/api/admin/ai/translate-copy', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.translateCopy);
app.post('/api/admin/ai/enhance-product-image', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.enhanceProductImage);
app.post(
  '/api/admin/ops/tickets',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']),
  (req, res) => OpsServicesController.submitClientTicket(req, res, 'SUPPLIER')
);
app.post(
  '/api/admin/ops/diagnose',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']),
  (req, res) => OpsServicesController.diagnoseClient(req, res, 'SUPPLIER')
);
app.post('/api/products/search-reindex', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.reindexSearch);
app.get('/api/products/export', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), AdminController.exportProducts);
app.patch('/api/products/:id/visibility', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.write'), AdminController.toggleProductVisibility);
app.post(
  '/api/products/:id/video',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']),
  requirePhoneVerified,
  requirePermission('products.write'),
  (req, res, next) => {
    import('./middleware/productVideoUpload.js')
      .then(({ productVideoUpload }) => {
        productVideoUpload(req, res, (err: any) => {
          if (err) {
            return res.status(400).json({
              error: err?.message || 'Invalid video upload.',
              errorKey: 'err_product_video_invalid'
            });
          }
          next();
        });
      })
      .catch((err) => {
        console.error('[video] multer load failed', err);
        res.status(500).json({ error: 'Video upload unavailable.', errorKey: 'err_product_video_ffmpeg' });
      });
  },
  AdminController.uploadProductVideo
);
app.delete(
  '/api/products/:id/video',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']),
  requirePhoneVerified,
  requirePermission('products.write'),
  AdminController.deleteProductVideo
);
app.delete('/api/products/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), requirePhoneVerified, requirePermission('products.delete'), AdminController.deleteProduct);

// Admins (org staff) — owner manages permissions in DB
app.get('/api/admins', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.listAdmins);
app.post('/api/admins', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.createAdmin);
app.put('/api/admins/:id', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.updateAdmin);
app.post('/api/admins/:id/status', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.setStaffStatus);
app.delete('/api/admins/:id', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.deleteAdmin);
app.get('/api/permissions/suggestions', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.listPermissionSuggestions);

app.get('/api/roles', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.listOrgRoles);
app.post('/api/roles', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.createOrgRole);
app.put('/api/roles/:id', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.updateOrgRole);
app.delete('/api/roles/:id', adminAuthorize(['SUPER_ADMIN']), requirePhoneVerified, requirePermission('admins.write'), AdminController.deleteOrgRole);

app.get('/api/orders', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']), AdminController.listOrders);
app.get('/api/orders/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']), AdminController.getOrder);
app.post('/api/orders', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']), requirePhoneVerified, requirePermission('orders.write'), AdminController.createOrder);
app.patch(
  '/api/orders/:id/status',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']),
  requirePhoneVerified,
  requirePermission('orders.write'),
  AdminController.updateOrderStatus
);
app.delete('/api/orders/:id', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('orders.delete'), AdminController.deleteOrder);
app.get('/api/coupons', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.listCoupons);
app.post(
  '/api/coupons',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  requirePermission('orders.write'),
  AdminController.createCoupon
);
app.patch(
  '/api/coupons/:id',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  requirePermission('orders.write'),
  AdminController.updateCoupon
);
app.get('/api/folders', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.getOrganizationFolders);
app.get('/api/settings', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), AdminController.getSettings);
app.post('/api/settings', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, requirePermission('settings.write'), AdminController.updateSettings);

// Seller KYC onboarding (private docs — not public /uploads)
app.get(
  '/api/seller/kyc',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER', 'SUPPORT_AGENT']),
  KycController.getMine
);
app.put(
  '/api/seller/kyc/profile',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  KycController.upsertProfile
);
app.post(
  '/api/seller/kyc/documents',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  KycController.uploadDocument
);
app.post(
  '/api/seller/kyc/terms',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  KycController.acceptTerms
);
app.post(
  '/api/seller/kyc/submit',
  adminAuthorize(['SUPER_ADMIN', 'ADMIN']),
  requirePhoneVerified,
  KycController.submit
);

// Platform KYC review (OWNER or permissions includes kyc.review)
app.get('/api/platform/kyc/sellers', platformAuthorize, KycController.listPending);
app.get('/api/platform/kyc/sellers/:sellerId', platformAuthorize, KycController.getSellerKyc);
app.get(
  '/api/platform/kyc/sellers/:sellerId/documents/:docId/file',
  platformAuthorize,
  KycController.servePlatformDocument
);
app.post('/api/platform/kyc/sellers/:sellerId/approve', platformAuthorize, KycController.approve);
app.post('/api/platform/kyc/sellers/:sellerId/reject', platformAuthorize, KycController.reject);
app.post('/api/platform/kyc/sellers/:sellerId/suspend', platformAuthorize, KycController.suspend);

// Short-lived signed KYC media (private bucket under LANI_DATA_ROOT/kyc).
// Express 4: use regex — path `*` is not a reliable multi-segment wildcard.
app.get(/^\/api\/kyc-private\/(.+)/, KycController.servePrivate);
app.get('/api/inquiries', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'SUPPORT_AGENT']), MarketplaceController.sellerListInquiries);
app.post('/api/inquiries/:id/reply', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'SUPPORT_AGENT']), requirePhoneVerified, MarketplaceController.sellerReplyInquiry);
app.get('/api/shipping-zones', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), MarketplaceController.sellerListShippingZones);
app.post('/api/shipping-zones', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), requirePhoneVerified, MarketplaceController.sellerUpsertShippingZone);
app.post('/api/admin/marketplace/recompute-metrics', adminAuthorize(['SUPER_ADMIN']), MarketplaceController.recomputeProductMetrics);
app.post('/api/platform/suppliers/:id/flags', platformAuthorize, MarketplaceController.platformSetSupplierFlags);
app.post('/api/platform/marketplace/feature-flags', platformAuthorize, MarketplaceRoadmapController.featureFlagsUpsert);
app.get('/api/platform/marketplace/feature-flags', platformAuthorize, MarketplaceRoadmapController.featureFlagsList);
app.get('/api/rfqs/open', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'SUPPORT_AGENT']), MarketplaceRoadmapController.listOpenRfqs);
app.post('/api/rfqs/:id/quotes', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'SUPPORT_AGENT']), requirePhoneVerified, MarketplaceRoadmapController.createRfqQuote);
app.post('/api/products/questions/:id/answer', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'SUPPORT_AGENT']), requirePhoneVerified, MarketplaceRoadmapController.answerQuestion);
app.get('/api/marketplace/analytics/summary', adminAuthorize(['SUPER_ADMIN', 'ADMIN']), MarketplaceRoadmapController.sellerAnalyticsSummary);
app.get('/api/marketplace/bulk-import-template', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF']), MarketplaceRoadmapController.bulkImportTemplate);
app.get('/api/driver/shift-stub', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'LOGISTICS_DRIVER']), MarketplaceRoadmapController.driverShiftStub);
app.get('/api/exchange-rate', adminAuthorize(['SUPER_ADMIN', 'ADMIN', 'WAREHOUSE_STAFF', 'LOGISTICS_DRIVER']), AdminController.getLiveExchangeRate);

// API endpoint to serve translations dictionary dynamically to the client SPA.
// Read JSON from disk so locale edits apply without restarting i18next.
app.get('/api/translations', (req, res) => {
  try {
    const cacheKey = 'api:translations:v1';
    const cached = cacheService.get<Record<string, { translation: Record<string, string> }>>(cacheKey);
    if (cached) {
      res.setHeader('X-Cache', 'HIT');
      res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=600, stale-while-revalidate=60');
      return res.json(cached);
    }
    const localesDir = path.join(__dirname, 'locales');
    const srcDir = path.join(__dirname, '..', 'src', 'locales');
    const dir = fs.existsSync(path.join(srcDir, 'en.json')) ? srcDir : localesDir;
    const pack: Record<string, { translation: Record<string, string> }> = {};
    for (const lang of ['ckb', 'en', 'ar'] as const) {
      const file = path.join(dir, `${lang}.json`);
      if (!fs.existsSync(file)) continue;
      pack[lang] = { translation: JSON.parse(fs.readFileSync(file, 'utf8')) };
    }
    if (!pack.en && !pack.ckb) {
      return res.status(500).json({ error: 'Translations not loaded', errorKey: 'err_translations_not_loaded' });
    }
    cacheService.set(cacheKey, pack, 5 * 60 * 1000);
    res.setHeader('X-Cache', 'MISS');
    res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=600, stale-while-revalidate=60');
    res.json(pack);
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Translations not loaded', errorKey: 'err_translations_not_loaded' });
  }
});

// API key integration bridge for external apps (React, Flutter, RN, static web)
// NOTE: Do NOT embed org API keys in mobile apps. Prefer /api/storefront/* below.
app.get('/api/integration/dashboard', authorizeApiKey, AdminController.getDashboard);
app.get('/api/integration/products', authorizeApiKey, AdminController.listProducts);
app.get('/api/integration/orders', authorizeApiKey, AdminController.listOrders);
app.post('/api/integration/orders', authorizeApiKey, AdminController.createOrder);
app.get('/api/integration/logs', authorizeApiKey, AdminController.listLogs);
app.get('/api/integration/settings', authorizeApiKey, AdminController.getSettings);
app.get('/api/integration/exchange-rate', authorizeApiKey, AdminController.getLiveExchangeRate);

// ── Lani customer storefront (public browse + buyer JWT) ──────────────
// Secure mobile path: no secrets in the app binary; guests browse freely;
// buyer Bearer tokens only for cart / wishlist / checkout / profile.
app.get('/api/storefront/health', storefrontLimiter, StorefrontController.health);
app.post('/api/storefront/telemetry', storefrontLimiter, StorefrontController.telemetry);
app.post(
  '/api/storefront/events',
  storefrontLimiter,
  optionalBuyer,
  FunnelEventsController.ingest
);
app.get('/api/storefront/lead-magnets/:slug', storefrontLimiter, LeadMagnetController.get);
app.post(
  '/api/storefront/lead-magnets/:slug/capture',
  authLimiter,
  LeadMagnetController.capture
);
app.post(
  '/api/storefront/lead-magnets/:slug/unlock',
  authLimiter,
  LeadMagnetController.unlock
);
app.get('/api/storefront/discovery', storefrontLimiter, optionalBuyer, StorefrontController.discovery);
app.get(
  '/api/storefront/categories',
  storefrontLimiter,
  // Lane must be resolved before the cache key is built. Guests stay PUBLIC.
  optionalBuyer,
  shortPublicGetCache(60_000, (req) => {
    const lane =
      String((req as any).dataLane || (req as any).buyer?.dataLane || 'PUBLIC').toUpperCase() ===
      'TEST'
        ? 'TEST'
        : 'PUBLIC';
    return queryCacheKey(`sf:cats:${lane}`, req, ['all', 'tree']);
  }),
  StorefrontController.listCategories
);
app.get('/api/storefront/categories/:id/attributes', storefrontLimiter, StorefrontController.listCategoryAttributes);
app.get('/api/storefront/chrome', storefrontLimiter, MarketplaceController.buyerChrome);
app.get('/api/storefront/deals', storefrontLimiter, optionalBuyer, MarketplaceController.listDeals);
app.get('/api/storefront/monetization', storefrontLimiter, PromotionsController.publicCatalog);
app.get('/api/storefront/wallet', storefrontLimiter, authorizeBuyer, WalletController.buyerWallet);
app.post('/api/storefront/wallet/topup', storefrontLimiter, authorizeBuyer, WalletController.buyerTopup);
app.get('/api/storefront/wallet/topup/:id', storefrontLimiter, authorizeBuyer, WalletController.buyerTopupStatus);
app.get('/api/storefront/membership/plus', storefrontLimiter, authorizeBuyer, PromotionsController.getPlus);
app.post('/api/storefront/membership/plus', storefrontLimiter, authorizeBuyer, PromotionsController.buyPlus);
app.get(
  '/api/storefront/auth/otp-limits',
  storefrontLimiter,
  PromotionsController.otpLimits
);
app.get(
  '/api/storefront/membership/plus/purchases',
  storefrontLimiter,
  authorizeBuyer,
  PromotionsController.listPlusPurchases
);
app.get(
  '/api/storefront/membership/plus/purchases/:id',
  storefrontLimiter,
  authorizeBuyer,
  PromotionsController.getPlusPurchase
);
app.post(
  '/api/storefront/membership/plus/purchases/:id/restore',
  storefrontLimiter,
  authorizeBuyer,
  PromotionsController.restorePlusPurchase
);
app.get('/api/storefront/order-protection', storefrontLimiter, MarketplaceController.orderProtection);
app.get('/api/storefront/suppliers', storefrontLimiter, optionalBuyer, MarketplaceController.listSuppliers);
app.get(
  '/api/storefront/suppliers/saved',
  storefrontLimiter,
  authorizeBuyer,
  MarketplaceController.listSavedSuppliers
);
app.get(
  '/api/storefront/suppliers/saved/feed',
  storefrontLimiter,
  authorizeBuyer,
  MarketplaceController.listFollowingFeed
);
app.get(
  '/api/storefront/suppliers/:id',
  storefrontLimiter,
  optionalBuyer,
  MarketplaceController.getSupplier
);
app.post('/api/storefront/suppliers/:id/save', storefrontLimiter, authorizeBuyer, MarketplaceController.saveSupplier);
app.delete('/api/storefront/suppliers/:id/save', storefrontLimiter, authorizeBuyer, MarketplaceController.unsaveSupplier);
app.post('/api/storefront/inquiries', authLimiter, optionalBuyer, MarketplaceController.createInquiry);
app.post('/api/storefront/rfqs', authLimiter, optionalBuyer, MarketplaceController.createRfq);
app.post('/api/storefront/supplier-applications', authLimiter, MarketplaceController.createSupplierApplication);
app.post('/api/storefront/contact', emailSendLimiter, MarketplaceController.submitContact);

// Sobot-style live draft + visitor context (Chatwoot Dashboard Apps / buyer WebView)
// Sobot-style live draft + visitor context (Chatwoot Dashboard Apps / buyer app)
app.post('/api/support/live-draft', liveDraftPostLimiter, postLiveDraft);
app.delete('/api/support/live-draft', liveDraftPostLimiter, clearLiveDraft);
app.get('/api/support/live-draft/stream', streamLiveDrafts);
app.get('/api/support/live-draft', liveDraftReadLimiter, listLiveDrafts);
app.get('/api/support/live-draft/:key', liveDraftReadLimiter, getLiveDraft);
app.get('/api/support/visitor-context', liveDraftReadLimiter, getVisitorContext);
app.post('/api/support/chat/session', liveDraftLimiter, chatSession);
app.get('/api/support/chat/messages', liveDraftLimiter, chatListMessages);
app.post(
  '/api/support/chat/messages',
  liveDraftLimiter,
  supportChatUpload.single('file'),
  chatSendMessage
);
app.patch(
  '/api/support/chat/messages/:id/csat',
  liveDraftLimiter,
  chatSubmitCsat
);
app.post('/api/support/chat/typing', liveDraftLimiter, chatToggleTyping);
app.patch('/api/support/chat/identify', liveDraftLimiter, chatIdentify);

app.get('/api/platform/supplier-applications', platformAuthorize, MarketplaceController.listSupplierApplications);
app.patch('/api/platform/supplier-applications/:id', platformAuthorize, MarketplaceController.updateSupplierApplication);
app.get('/api/platform/monetization/settings', platformAuthorize, PromotionsController.adminGetSettings);
app.put('/api/platform/monetization/settings', platformAuthorize, PromotionsController.adminPutSettings);
app.get('/api/platform/monetization/promotions', platformAuthorize, PromotionsController.adminListPromotions);
app.get('/api/platform/monetization/memberships', platformAuthorize, PromotionsController.adminListMemberships);
app.post('/api/platform/coupons', platformAuthorize, PromotionsController.adminCreatePlatformCoupon);
app.get('/api/storefront/loyalty', storefrontLimiter, authorizeBuyer, MarketplaceController.getLoyalty);
app.get('/api/storefront/marketplace/status', storefrontLimiter, MarketplaceController.roadmapStatus);
app.get('/api/storefront/marketplace/search', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.searchMarketplace);
app.post('/api/storefront/marketplace/image-search', authLimiter, optionalBuyer, MarketplaceRoadmapController.imageSearch);
app.get('/api/storefront/reco-rail', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.recoRail);
app.post('/api/storefront/recent-views', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.recentViews);
app.post('/api/storefront/sample-request', authLimiter, optionalBuyer, MarketplaceRoadmapController.sampleRequest);
app.get('/api/storefront/live-sessions', storefrontLimiter, MarketplaceRoadmapController.liveSessions);
app.get('/api/storefront/refurbished/eligibility', storefrontLimiter, MarketplaceRoadmapController.refurbishedEligibility);
app.post('/api/storefront/shipping-quote', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.shippingQuote);
app.get('/api/storefront/loyalty/earn-preview', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.loyaltyEarnPreview);
app.get('/api/storefront/referral', storefrontLimiter, authorizeBuyer, MarketplaceRoadmapController.referralCode);
app.post('/api/storefront/referral', authLimiter, authorizeBuyer, MarketplaceRoadmapController.referralCode);
app.post('/api/storefront/price-alerts', authLimiter, authorizeBuyer, MarketplaceRoadmapController.priceAlert);
app.post('/api/storefront/ai-guided-sourcing', aiSearchLimiter, optionalBuyer, MarketplaceRoadmapController.aiGuidedSourcing);
app.get('/api/storefront/vertical-pack', storefrontLimiter, MarketplaceRoadmapController.verticalPackMeta);
app.get('/api/storefront/fintech-offers', storefrontLimiter, MarketplaceRoadmapController.fintechOffers);
app.get('/api/storefront/creator-storefront', storefrontLimiter, MarketplaceRoadmapController.creatorStorefront);
app.post('/api/storefront/wishlist/share', storefrontLimiter, authorizeBuyer, MarketplaceRoadmapController.wishlistSocial);
app.post('/api/storefront/compare', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.compareTray);
app.get(
  '/api/storefront/products',
  storefrontLimiter,
  optionalBuyer,
  shortPublicGetCache(30_000, (req) => {
    // Don't cache search / id-batch / empty sentinel — high cardinality + fresher results.
    // Lane from optionalBuyer must be part of the key so PUBLIC guests ≠ TEST buyers.
    if (req.query.q || req.query.search || req.query.ids || req.query.empty) return null;
    const lane =
      String((req as any).dataLane || (req as any).buyer?.dataLane || 'PUBLIC').toUpperCase() ===
      'TEST'
        ? 'TEST'
        : 'PUBLIC';
    return queryCacheKey(`sf:prods:${lane}`, req, [
      'sellerId',
      'category',
      'categoryId',
      'category_id',
      'brand',
      'material',
      'color',
      'size',
      'minPrice',
      'maxPrice',
      'sort',
      'vip',
      'discounts',
      'page',
      'pageSize'
    ]);
  }),
  StorefrontController.listProducts
);
app.get('/api/storefront/products/:id/offers', storefrontLimiter, optionalBuyer, MarketplaceRoadmapController.conditionOffers);
app.get('/api/storefront/products/:id/review-topics', storefrontLimiter, MarketplaceRoadmapController.reviewTopics);
app.get(
  '/api/storefront/products/:id',
  storefrontLimiter,
  optionalBuyer,
  shortPublicGetCache(20_000, (req) => {
    const lane =
      String((req as any).dataLane || (req as any).buyer?.dataLane || 'PUBLIC').toUpperCase() ===
      'TEST'
        ? 'TEST'
        : 'PUBLIC';
    return `sf:prod:${lane}:${String(req.params.id || '').trim()}`;
  }),
  StorefrontController.getProduct
);
app.get('/api/storefront/products/:id/questions', storefrontLimiter, optionalBuyer, MarketplaceController.listQuestions);
app.post('/api/storefront/products/:id/questions', authLimiter, optionalBuyer, MarketplaceController.askQuestion);
app.get(
  '/api/storefront/products/:id/reviews',
  storefrontLimiter,
  optionalBuyer,
  StorefrontController.listReviews
);
app.post(
  '/api/storefront/products/:id/reviews',
  authLimiter,
  authorizeBuyer,
  StorefrontController.upsertReview
);
app.post('/api/storefront/ai-search', aiSearchLimiter, StorefrontController.aiSearch);
app.post('/api/storefront/ai-chat', aiSearchLimiter, authorizeBuyer, StorefrontController.aiChat);
app.post('/api/storefront/ai-speech', aiSearchLimiter, authorizeBuyer, StorefrontController.aiSpeak);
app.post('/api/storefront/ai-transcribe', aiSearchLimiter, authorizeBuyer, StorefrontController.aiTranscribe);
app.post(
  '/api/storefront/ops/tickets',
  authLimiter,
  authorizeBuyer,
  (req, res) => OpsServicesController.submitClientTicket(req, res, 'BUYER')
);
app.post(
  '/api/storefront/ops/diagnose',
  authLimiter,
  authorizeBuyer,
  (req, res) => OpsServicesController.diagnoseClient(req, res, 'BUYER')
);

app.post('/api/storefront/auth/register', authLimiter, StorefrontController.register);
app.post(
  '/api/storefront/auth/send-register-otp',
  authLimiter,
  StorefrontController.sendRegisterOtp
);
app.post(
  '/api/storefront/auth/complete-register-phone',
  authLimiter,
  StorefrontController.completeRegisterPhoneVerify
);
app.post(
  '/api/storefront/auth/send-login-otp',
  authLimiter,
  StorefrontController.sendLoginOtp
);
app.post(
  '/api/storefront/auth/verify-login-otp',
  authLimiter,
  StorefrontController.verifyLoginOtp
);
app.post(
  '/api/storefront/auth/2fa/verify',
  authLimiter,
  StorefrontController.verifyLogin2fa
);
app.post(
  '/api/storefront/auth/totp/setup',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.totpSetup
);
app.post(
  '/api/storefront/auth/totp/confirm',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.totpConfirm
);
app.post(
  '/api/storefront/auth/totp/disable',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.totpDisable
);
app.post('/api/storefront/auth/login', authLimiter, StorefrontController.login);
app.post('/api/storefront/auth/google', authLimiter, StorefrontController.loginWithGoogle);
app.post('/api/storefront/auth/deletion/cancel', authLimiter, StorefrontController.cancelDeletion);
app.post('/api/storefront/auth/refresh', authLimiter, StorefrontController.refresh);
app.post('/api/storefront/auth/logout', storefrontLimiter, authorizeBuyer, StorefrontController.logout);
app.post('/api/storefront/auth/forgot-password', authLimiter, StorefrontController.forgotPassword);
app.post('/api/storefront/auth/reset-password', authLimiter, StorefrontController.resetPassword);
app.get('/api/storefront/auth/me', storefrontLimiter, authorizeBuyer, StorefrontController.me);
app.patch('/api/storefront/auth/me', storefrontLimiter, authorizeBuyer, StorefrontController.updateMe);
app.delete('/api/storefront/auth/me', storefrontLimiter, authorizeBuyer, StorefrontController.deleteMe);
app.post(
  '/api/storefront/auth/send-phone-otp',
  authLimiter,
  authorizeBuyer,
  StorefrontController.sendProfilePhoneOtp
);
app.post(
  '/api/storefront/auth/confirm-phone',
  authLimiter,
  authorizeBuyer,
  StorefrontController.confirmProfilePhone
);
app.post(
  '/api/storefront/self-update-link',
  storefrontLimiter,
  optionalBuyer,
  mintSelfUpdateLinkForAudience('BUYER')
);

app.get('/api/storefront/cart', storefrontLimiter, authorizeBuyer, StorefrontController.getCart);
app.put('/api/storefront/cart', storefrontLimiter, authorizeBuyer, StorefrontController.upsertCartItem);
app.get('/api/storefront/wishlist', storefrontLimiter, authorizeBuyer, StorefrontController.getWishlist);
app.post('/api/storefront/wishlist/toggle', storefrontLimiter, authorizeBuyer, StorefrontController.toggleWishlist);
app.post(
  '/api/storefront/checkout',
  authLimiter,
  authorizeBuyer,
  requireBuyerPhoneVerified,
  StorefrontController.checkout
);
app.post(
  '/api/storefront/coupons/preview',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.previewCoupon
);
app.get('/api/storefront/orders', storefrontLimiter, authorizeBuyer, StorefrontController.listOrders);
app.get('/api/storefront/orders/:id', storefrontLimiter, authorizeBuyer, StorefrontController.getOrder);
app.get('/api/storefront/orders/:id/tracking', storefrontLimiter, authorizeBuyer, MarketplaceRoadmapController.trackingTimeline);
app.get('/api/storefront/orders/:id/messages', storefrontLimiter, authorizeBuyer, (_req, res) => {
  res.status(410).json({ error: 'Order messaging is disabled.', errorKey: 'err_chat_disabled' });
});
app.post('/api/storefront/orders/:id/messages', storefrontLimiter, authorizeBuyer, (_req, res) => {
  res.status(410).json({ error: 'Order messaging is disabled.', errorKey: 'err_chat_disabled' });
});
app.post('/api/storefront/insights', storefrontLimiter, SellerOpsController.ingestInsight);
app.get('/api/storefront/addresses', storefrontLimiter, authorizeBuyer, StorefrontController.listAddresses);
app.post('/api/storefront/addresses', storefrontLimiter, authorizeBuyer, StorefrontController.upsertAddress);
app.delete(
  '/api/storefront/addresses/:id',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.deleteAddress
);
app.get(
  '/api/storefront/push-config',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.pushConfig
);
app.post(
  '/api/storefront/push-token',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.registerPushToken
);
app.delete(
  '/api/storefront/push-token',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.unregisterPushToken
);
app.get(
  '/api/storefront/seller-reviews',
  storefrontLimiter,
  optionalBuyer,
  StorefrontController.listSellerReviews
);
app.post(
  '/api/storefront/seller-reviews',
  authLimiter,
  authorizeBuyer,
  StorefrontController.upsertSellerReview
);
app.post(
  '/api/storefront/orders/:id/cancel',
  authLimiter,
  authorizeBuyer,
  StorefrontController.cancelOrder
);
app.post(
  '/api/storefront/orders/:id/return',
  authLimiter,
  authorizeBuyer,
  StorefrontController.requestReturn
);
app.get('/api/storefront/payment-methods', storefrontLimiter, StorefrontController.paymentMethods);
app.get(
  '/api/storefront/payments/qi/mobile-config',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.qiMobileConfig
);
app.post(
  '/api/storefront/orders/:id/qi/charge',
  authLimiter,
  authorizeBuyer,
  StorefrontController.qiCharge
);
app.get(
  '/api/storefront/orders/:id/payment-status',
  storefrontLimiter,
  authorizeBuyer,
  StorefrontController.paymentStatus
);

// Provider webhooks / IPN — server-authoritative; never trust client "I paid"
app.post('/api/payments/fib/webhook', webhookLimiter, PaymentWebhookController.fibWebhook);
app.post('/api/payments/fastpay/ipn', webhookLimiter, PaymentWebhookController.fastpayIpn);
app.post('/api/payments/zain/callback', webhookLimiter, PaymentWebhookController.zainCallback);
app.get('/api/payments/zain/callback', webhookLimiter, PaymentWebhookController.zainCallback);
app.post('/api/payments/qi/webhook', webhookLimiter, PaymentWebhookController.qiWebhook);
app.get('/api/payments/demo/:provider/:ref', PaymentDemoController.demoPage);
app.get('/api/payments/demo/:provider/:ref/return', PaymentDemoController.demoReturn);
app.get('/api/payments/qi/demo/:ref', (req, res) => {
  (req.params as { provider?: string }).provider = 'qi';
  return PaymentDemoController.demoPage(req, res);
});
app.get('/api/payments/qi/demo/:ref/return', (req, res) => {
  (req.params as { provider?: string }).provider = 'qi';
  return PaymentDemoController.demoReturn(req, res);
});
app.get('/api/payments/qi/return', PaymentWebhookController.qiReturnPage);
app.get('/api/payments/asiapay/demo/:ref', (req, res) => {
  (req.params as { provider?: string }).provider = 'asiapay';
  return PaymentDemoController.demoPage(req, res);
});
app.get('/api/payments/asiapay/demo/:ref/return', (req, res) => {
  (req.params as { provider?: string }).provider = 'asiapay';
  return PaymentDemoController.demoReturn(req, res);
});
app.get('/api/payments/asiapay/return', AsiaPayDemoController.returnPage);
app.post('/api/payments/asiapay/webhook', webhookLimiter, PaymentWebhookController.asiapayWebhook);

const adminPageKeys = new Set([
  'dashboard',
  'products',
  'categories',
  'orders',
  'customers',
  'admins',
  'roles',
  'settings',
  'account',
  'earnings',
  'coupons',
  'reports',
  'reviews',
  'inquiries',
  'rfqs',
  'shipping-zones',
  'audit',
  'security',
  'not-found'
]);

/** Pages that own a create modal at /admin/:page/new */
const adminNewModalPages = new Set([
  'products',
  'categories',
  'orders',
  'admins',
  'customers',
  'roles'
]);

const adminShellTabs = [
  'dashboard',
  'products',
  'categories',
  'orders',
  'admins',
  'roles',
  'settings',
  'earnings',
  'coupons',
  'reports',
  'reviews',
  'inquiries',
  'rfqs',
  'shipping-zones',
  'audit',
  'security'
] as const;

const pagesNeedingModals = new Set([
  'dashboard',
  'products',
  'categories',
  'orders',
  'admins',
  'customers',
  'roles',
  'coupons'
]);

const adminTemplateCache = new Map<string, string>();
const readPublicTemplate = (baseDir: string, relPath: string) => {
  const abs = path.join(__dirname, '../public', baseDir, relPath);
  // Always read HTML from disk so seller/staff UI edits apply without full redeploy.
  // (JS/CSS are static files; templates were stuck in production memory cache.)
  if (process.env.NODE_ENV === 'production' && !/\.html$/i.test(relPath)) {
    const cached = adminTemplateCache.get(abs);
    if (cached) return cached;
    const raw = fs.readFileSync(abs, 'utf8');
    adminTemplateCache.set(abs, raw);
    return raw;
  }
  return fs.readFileSync(abs, 'utf8');
};

const readSellerTemplate = (relPath: string) => readPublicTemplate('seller', relPath);
const readStaffTemplate = (relPath: string) => readPublicTemplate('staff', relPath);
/** @deprecated use readSellerTemplate */
const readAdminTemplate = readSellerTemplate;

const PANEL_PATH_SKIP_PREFIXES = [
  '/api',
  '/css',
  '/js',
  '/uploads',
  '/flags',
  '/seller',
  '/logo',
  '/favicon',
  '/manifest',
  '/login',
  '/signin',
  '/download'
];

const shouldPrefixPanelPath = (hrefPath: string): boolean => {
  if (!hrefPath.startsWith('/')) return false;
  if (hrefPath.startsWith('//')) return false;
  if (/^https?:/i.test(hrefPath)) return false;
  if (/^\/(en|ar|ckb|ku)(\/|$)/.test(hrefPath)) return false;
  for (const skip of PANEL_PATH_SKIP_PREFIXES) {
    if (hrefPath === skip || hrefPath.startsWith(`${skip}/`)) return false;
  }
  return true;
};

const prefixUiLang = (html: string, lang: string): string => {
  const withLang = (path: string) => {
    if (!shouldPrefixPanelPath(path)) return path;
    return `/${lang}${path === '/' ? '/downloads' : path}`;
  };

  let out = html.replace(
    /\b(href|action)=(["'])(\/[^"'#?]*)\2/gi,
    (_match, attr: string, quote: string, path: string) => `${attr}=${quote}${withLang(path)}${quote}`
  );

  const script = `<script>window.__UI_LANG__=${JSON.stringify(lang)};</script>`;
  out = out.replace('</head>', `${script}\n</head>`);
  return out;
};

const injectUiLangScript = (html: string, lang: string): string => {
  const script = `<script>window.__UI_LANG__=${JSON.stringify(lang)};</script>`;
  return html.replace('</head>', `${script}\n</head>`);
};

const readSysLangCookie = (req: express.Request): string | null => {
  const raw = String(req.headers.cookie || '');
  const m = raw.match(/(?:^|;\s*)sysLang=([^;]+)/i);
  if (!m) return null;
  try {
    return normalizeUiLang(decodeURIComponent(m[1]));
  } catch {
    return normalizeUiLang(m[1]);
  }
};

const resolvePanelLang = (req: express.Request, res: express.Response): string =>
  normalizeUiLang(res.locals.uiLang || readSysLangCookie(req) || 'ckb');

const panelLangPrefix = (res: express.Response, path: string, req?: express.Request): string => {
  const lang = normalizeUiLang(res.locals.uiLang || (req ? readSysLangCookie(req) : null) || 'ckb');
  const p = path.startsWith('/') ? path : `/${path}`;
  return shouldPrefixPanelPath(p) ? `/${lang}${p === '/' ? '/downloads' : p}` : p;
};

const isBareSellerPanelPath = (p: string): boolean => {
  if (p === '/' || p === '') return true;
  if (p === '/downloads' || p.startsWith('/downloads/')) return true;
  if (adminPageKeys.has(p.slice(1).split('/')[0])) return true;
  if (p === '/settings' || p.startsWith('/settings/')) return true;
  if (p === '/staff' || p.startsWith('/staff/')) return true;
  const parts = p.split('/').filter(Boolean);
  if (parts.length === 2 && parts[1] === 'new' && adminNewModalPages.has(parts[0])) return true;
  return false;
};

/** @deprecated Web panel removed — kept only for not-found styling fallback. */
const sendStaffPage = (pageKey: string, res: express.Response) => {
  if (pageKey === 'not-found') {
    return res.status(404).type('html').send(renderLani404(lani404ForHostRole('staff')));
  }
  return res.redirect(302, '/downloads');
};

/** Bare panel URLs → /:lang/... for HTML navigations on the seller host. */
app.use((req, res, next) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') return next();
  if ((req as any).uiLang) return next();
  const role = (req as any).hostRole;
  if (role !== 'sellers' && role !== 'any') return next();

  const accept = String(req.headers.accept || '');
  if (accept && !accept.includes('text/html') && !accept.includes('*/*')) return next();

  const p = req.path;
  if (/^\/(en|ar|ckb|ku)(\/|$)/.test(p)) return next();

  if (
    p.startsWith('/api')
    || p.startsWith('/css')
    || p.startsWith('/js')
    || p.startsWith('/uploads')
    || p.startsWith('/flags')
    || p.startsWith('/seller')
    || p.startsWith('/login')
    || p.startsWith('/signin')
    || p.startsWith('/download')
    || p === '/favicon.png'
    || p.startsWith('/logo')
    || p.startsWith('/manifest')
    || p.startsWith('/platform')
    || p.startsWith('/admin')
  ) {
    return next();
  }

  if (!isBareSellerPanelPath(p)) return next();

  const lang = resolvePanelLang(req, res);
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  const dest = p === '/' ? `/${lang}/downloads` : `/${lang}${p}`;
  return res.redirect(302, `${dest}${qs}`);
});

/** Customer store pages — before seller /:page gate. Skip sellers/staff/api hosts. */
const sitePageMap: Record<string, string> = {
  search: 'shop.html',
  shop: 'shop.html',
  product: 'product.html',
  cart: 'cart.html',
  checkout: 'checkout.html',
  account: 'account.html',
  addresses: 'addresses.html',
  login: 'login.html',
  register: 'register.html',
  wishlist: 'wishlist.html',
  orders: 'orders.html',
  order: 'order.html',
  notifications: 'notifications.html',
  categories: 'categories.html',
  suppliers: 'suppliers.html',
  supplier: 'supplier.html',
  deals: 'shop.html',
  marketplace: 'shop.html',
  support: 'support.html',
  sell: 'sell.html',
  chat: 'support.html',
  'live-support': 'support.html',
  rfq: 'rfq.html',
  privacy: 'privacy.html',
  'privacy-policy': 'privacy.html',
  terms: 'terms.html',
  rules: 'rules.html',
  returns: 'returns.html',
  'delete-account': 'delete-account.html',
  go: 'go.html',
  links: 'go.html',
};
/** Paths that collide with seller panel — only on app host (or explicit .html). */
const siteAppOnlySlugs = new Set(['login', 'register', 'account', 'orders', 'addresses', 'notifications']);
const sendSitePage = (file: string, res: express.Response) => {
  const bundled = path.join(__dirname, '../site-pages', file);
  const published = path.join(sitePublicDir, file);
  const abs = fs.existsSync(bundled) ? bundled : published;
  if (!fs.existsSync(abs)) {
    return res.status(404).type('html').send(renderLani404(lani404ForHostRole('app')));
  }
  // Privacy / legal pages must pass Play Console URL crawlers (and similar bots).
  // Play has soft-rejected /privacy as "page not found" when framed checks fail under
  // SAMEORIGIN / COOP same-origin even though GET returns 200 with valid HTML.
  if (file === 'shop.html' || file === 'privacy.html' || file === 'terms.html' || file === 'rules.html' || file === 'returns.html' || file === 'support.html' || file === 'sell.html' || file === 'delete-account.html') {
    res.setHeader('Cache-Control', 'public, max-age=300');
  }
  if (file === 'privacy.html' || file === 'terms.html' || file === 'rules.html' || file === 'returns.html' || file === 'delete-account.html') {
    res.setHeader('Cache-Control', 'public, max-age=300');
    res.removeHeader('X-Frame-Options');
    res.setHeader('Cross-Origin-Opener-Policy', 'unsafe-none');
    res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; base-uri 'self'; form-action 'self'; frame-ancestors *; object-src 'none'; img-src 'self' data:; style-src 'self' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com data:; script-src 'self'; connect-src 'self'",
    );
  }
  const pageReq = res.req;
  const chosenLang = pageReq ? chosenPublicLang(pageReq) : '';
  const pageLang = chosenLang || 'ckb';
  res.setHeader('Content-Language', pageLang);
  res.setHeader('X-Layout-Direction', pageLang === 'en' ? 'ltr' : 'rtl');
  if (chosenLang && pageReq) {
    const secure = Boolean(pageReq.secure || pageReq.headers['x-forwarded-proto'] === 'https');
    res.append(
      'Set-Cookie',
      `lani_lang=${chosenLang}; Path=/; Max-Age=31536000; SameSite=Lax${secure ? '; Secure' : ''}`,
    );
    res.setHeader('Vary', 'Cookie');
    res.setHeader('Cache-Control', 'private, max-age=300');
  }
  // Fast HEAD for Play / crawlers — avoid sendFile stalls that look like "page not found".
  if (res.req?.method === 'HEAD') {
    try {
      const st = fs.statSync(abs);
      res.status(200);
      res.type('html');
      res.setHeader('Content-Length', String(st.size));
      res.setHeader('Cache-Control', 'public, max-age=300');
      return res.end();
    } catch {
      return res.status(404).end();
    }
  }
  if (chosenLang === 'ckb' || chosenLang === 'en') {
    const html = publicPageHtml(fs.readFileSync(abs, 'utf8'), chosenLang);
    return res.type('html').send(html);
  }
  res.type('html').sendFile(abs);
};
/** Buy-only storefront: no supplier directory / RFQ. Supplier profile pages are allowed. */
const siteBuyerBlockedSlugs = new Set([
  'suppliers',
  'rfq',
  'shop',
  'search',
  'deals',
  'marketplace',
]);
for (const [slug, file] of Object.entries(sitePageMap)) {
  // Include trailing-slash variants — Play / crawlers often request /privacy/ and
  // used to fall through to /not-found (blocking Play Console policy checks).
  app.get([`/${slug}`, `/${slug}/`, `/${slug}.html`], (req, res, next) => {
    const role = (req as any).hostRole;
    if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
    if (siteBuyerBlockedSlugs.has(slug)) {
      return res.redirect(302, '/');
    }
    // Avoid stealing seller /login|/account on local "any" host — require .html or app host.
    if (siteAppOnlySlugs.has(slug) && role !== 'app' && !req.path.endsWith('.html')) {
      return next();
    }
    // Pretty URLs: /shop.html → /shop. Trailing slash: serve same page (200) so
    // Play / crawlers that request /privacy/ don't treat a redirect as missing.
    if (req.path.endsWith('.html')) {
      const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
      return res.redirect(301, `/${slug}${qs}`);
    }
    return sendSitePage(file, res);
  });
}

/** Lead magnets — /l/wholesale|/l/pay|/l/seller (Top-100 #5–9). */
const LEAD_MAGNET_PAGES = new Set(['wholesale', 'pay', 'seller']);
app.get(['/l/:slug', '/l/:slug/'], (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const slug = String(req.params.slug || '').trim().toLowerCase();
  if (!LEAD_MAGNET_PAGES.has(slug)) {
    return res.status(404).type('html').send(renderLani404(lani404ForHostRole('app')));
  }
  return sendSitePage('lead-magnet.html', res);
});
app.get(['/l', '/l/'], (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  return res.redirect(302, `/go${qs}`);
});

/** Old app share links used /product/:id — redirect to website query form. */
app.get('/product/:id', (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const id = String(req.params.id || '').trim();
  if (!id || id === 'undefined' || id.includes('.')) return next();
  const q = new URLSearchParams();
  q.set('id', id);
  for (const [key, val] of Object.entries(req.query)) {
    if (key === 'id') continue;
    if (typeof val === 'string' && val) q.set(key, val);
    else if (Array.isArray(val) && val[0] != null) q.set(key, String(val[0]));
  }
  return res.redirect(302, `/product?${q.toString()}`);
});

/** Supplier share short links `/p/LC-********` → website PDP. */
app.get('/p/:id', (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const id = String(req.params.id || '').trim();
  if (!id || id === 'undefined' || id.includes('.')) return next();
  return res.redirect(302, `/product?id=${encodeURIComponent(id)}`);
});

app.get('/supplier/:id', (req, res, next) => {
  const role = (req as any).hostRole;
  if (role === 'sellers' || role === 'staff' || role === 'api' || role === 'docs') return next();
  const id = String(req.params.id || '').trim();
  if (!id || id === 'undefined' || id.includes('.')) return next();
  return res.redirect(302, `/supplier?id=${encodeURIComponent(id)}`);
});

// Settings and former panel pages → download portal.
const redirectSellerPanelToDownloads = (_req: express.Request, res: express.Response) =>
  res.redirect(302, panelLangPrefix(res, '/downloads'));

app.get('/downloads', (req, res) => {
  if ((req as any).hostRole === 'staff') return redirectRetiredOpsHost(req, res, 'staff');
  if ((req as any).hostRole === 'sellers') return redirectRetiredOpsHost(req, res, 'sellers');
  return redirectRetiredOpsHost(req, res, 'sellers');
});

/** Opaque installer SSO: long token → cookie → /dl/:sig (no filename in URL). */
app.get(['/go/:token', '/install/:token'], async (req, res) => {
  const role = (req as any).hostRole || 'any';
  const token = String(req.params.token || '').trim();
  // Legacy hosts may still redeem without ?app=; download.* requires audience via query.
  if (role === 'staff') {
    return redeemInstallInvite(req, res, token, 'ADMIN');
  }
  if (role === 'sellers') {
    return redeemInstallInvite(req, res, token, 'SUPPLIER');
  }
  const app = String(req.query.app || '').toLowerCase();
  const audience =
    app === 'admin' || app === 'staff'
      ? 'ADMIN'
      : app === 'buyer' || app === 'store' || app === 'site'
        ? 'BUYER'
        : 'SUPPLIER';
  return redeemInstallInvite(req, res, token, audience);
});

/** Signed binary stream — valid /dl/:sig alone authorizes (SSO for updaters + invite buttons). */
app.get('/dl/:sig', async (req, res) => {
  const role = (req as any).hostRole || 'any';
  const verified = verifyDlSig(String(req.params.sig || ''));
  if (!verified) {
    return res.status(404).type('text/plain').send('Not Found');
  }
  if (role === 'staff' && verified.audience !== 'ADMIN') {
    return res.status(404).type('text/plain').send('Not Found');
  }
  if (role === 'sellers' && verified.audience !== 'SUPPLIER') {
    return res.status(404).type('text/plain').send('Not Found');
  }

  if (verified.inviteId) {
    const gate = await consumeInstallInviteOnDownload(verified.inviteId);
    if (gate === 'revoked') {
      return res.status(410).type('html').send(
        `<!DOCTYPE html><html><head><meta charset="utf-8"/><title>Link revoked</title></head>
         <body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto">
         <h1>Link revoked</h1><p>Ask an admin for a new installer link.</p></body></html>`
      );
    }
    if (gate === 'expired') {
      return res.status(410).type('html').send(
        `<!DOCTYPE html><html><head><meta charset="utf-8"/><title>Link expired</title></head>
         <body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto">
         <h1>Link expired</h1><p>This installer link has timed out. Ask an admin for a new one.</p></body></html>`
      );
    }
    if (gate === 'exhausted' || gate === 'missing') {
      return res.status(410).type('html').send(
        `<!DOCTYPE html><html><head><meta charset="utf-8"/><title>Link already used</title></head>
         <body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto">
         <h1>Link already used</h1><p>Ask an admin for a new installer link.</p></body></html>`
      );
    }
  }

  return streamInstallArtifact(res, verified.audience, verified.artifact);
});

app.get('/settings', requireOrgPageSession, redirectSellerPanelToDownloads);
app.get('/settings/:section', requireOrgPageSession, redirectSellerPanelToDownloads);

app.get('/:page', requireOrgPageSession, (req, res, next) => {
  const pageKey = req.params.page;
  if (
    pageKey === 'api'
    || pageKey === 'css'
    || pageKey === 'js'
    || pageKey === 'uploads'
    || pageKey === 'flags'
    || pageKey === 'login'
    || pageKey === 'signin'
    || pageKey === 'seller'
    || pageKey === 'platform'
    || pageKey === 'downloads'
    || pageKey === 'download'
    || pageKey === 'install'
    || pageKey === 'go'
    || pageKey === 'dl'
    || pageKey.startsWith('.')
  ) {
    return next();
  }
  if (pageKey === 'not-found') {
    return sendHostNotFound(req, res);
  }
  if (adminPageKeys.has(pageKey) || pageKey === 'staff' || pageKey === 'account' || pageKey === 'audit') {
    return redirectSellerPanelToDownloads(req, res);
  }
  return res.redirect(302, panelLangPrefix(res, '/not-found'));
});

app.get('/:page/new', requireOrgPageSession, (req, res, next) => {
  const pageKey = req.params.page;
  if (pageKey === 'api' || pageKey === 'downloads' || pageKey === 'download') return next();
  if (adminPageKeys.has(pageKey) || pageKey === 'staff' || adminNewModalPages.has(pageKey)) {
    return redirectSellerPanelToDownloads(req, res);
  }
  return res.redirect(302, panelLangPrefix(res, '/not-found'));
});

// Final HTML 404 — per-hostname styled page (API stays plain / JSON).
app.use((req, res, next) => {
  if (res.headersSent) return next();
  const role = (req as any).hostRole;
  if (role === 'api' || req.path.startsWith('/api/')) {
    // api.* host: blank. Other hosts hitting /api by mistake: empty JSON-less 404.
    if (role === 'api') {
      res.removeHeader('X-Lani-Surface');
      return res.status(404).type('text/plain').send('');
    }
    return res.status(404).json({ error: 'Not Found', errorKey: 'err_not_found' });
  }
  if (
    req.path.startsWith('/css') ||
    req.path.startsWith('/js') ||
    req.path.startsWith('/uploads') ||
    req.path === '/favicon.png'
  ) {
    return res.status(404).end();
  }
  // Staff: logged-out traffic already redirected in host gate; signed-in → not-found
  if (role === 'staff' && !readPlatformSession(req)?.u) {
    return res.redirect(302, '/login');
  }
  return res.redirect(302, '/not-found');
});

const httpServer = http.createServer(app);
httpServer.on('upgrade', (req, socket, head) => {
  if (supportWsUpgrade(req, socket, head)) return;
  socket.destroy();
});

const bindHost = String(process.env.BIND_HOST || '127.0.0.1').trim() || '127.0.0.1';
httpServer.listen(Number(ENV.PORT) || 3000, bindHost, () => {
  void refreshOperatorApiHosts();
  setInterval(() => {
    void refreshOperatorApiHosts();
  }, 60_000).unref();
  console.log(`[Lani Core Backend Engine System Operational]`);
  console.log(`Side: ${ENV.LANI_SIDE}`);
  console.log(`Port binding: ${bindHost}:${ENV.PORT}`);
  console.log(`Timezone lock verified: ${process.env.TZ || 'Asia/Baghdad'}`);
  const instance = String(process.env.NODE_APP_INSTANCE ?? '0');
  const isPrimaryWorker = instance === '0';
  if (isPrimaryWorker) {
    import('./modules/storefrontTokens.js')
      .then(({ purgeDueBuyerDeletions }) => purgeDueBuyerDeletions())
      .catch((err) => console.warn('[buyer-delete] purge failed', err?.message || err));
    import('./services/staffStores.js')
      .then(({ ensureLaniCenterStore }) => ensureLaniCenterStore())
      .catch((err) => console.warn('[lani-center] setup failed', err?.message || err));
    import('./utils/productVariants.js')
      .then(({ migrateLegacyVariantSkus }) => migrateLegacyVariantSkus())
      .then((n) => {
        if (n) console.log(`[sku] rewrote ${n} legacy P-/prefix IDs to LC-********`);
      })
      .catch((err) => console.warn('[sku] migrate failed', err?.message || err));
    // Idempotent: Prisma migrate may be blocked on this host; keep enum in sync for KYC uploads.
    prisma
      .$executeRawUnsafe(
        `ALTER TYPE "SellerForensicAction" ADD VALUE IF NOT EXISTS 'KYC_DOC_UPLOAD'`
      )
      .then(() => console.log('[kyc] SellerForensicAction KYC_DOC_UPLOAD ensured'))
      .catch((err) => console.warn('[kyc] enum ensure failed', err?.message || err));
    import('./services/securityAuditSchedule.js')
      .then(({ startSecurityAuditScheduler }) => startSecurityAuditScheduler())
      .catch((err) => console.warn('[securityAudit] scheduler boot failed', err?.message || err));
    import('./services/settlement/job.js')
      .then(({ startSettlementSchedule }) => startSettlementSchedule())
      .catch((err) => console.warn('[settlementJob] scheduler boot failed', err?.message || err));
    import('./services/dropship/fulfillment.js')
      .then(({ startDropshipSchedule }) => startDropshipSchedule())
      .catch((err) => console.warn('[dropship] scheduler boot failed', err?.message || err));
    import('./services/funnelLeakReport.js')
      .then(({ startFunnelLeakSchedule }) => startFunnelLeakSchedule())
      .catch((err) => console.warn('[funnel] scheduler boot failed', err?.message || err));
    import('./services/buyerEngagementPush.js')
      .then(({ startBuyerEngagementSchedule }) => startBuyerEngagementSchedule())
      .catch((err) => console.warn('[engagement] scheduler boot failed', err?.message || err));
    const releaseHolds = () =>
      import('./services/payments/expireHolds.js')
        .then(({ sweepExpiredPaymentHolds }) => sweepExpiredPaymentHolds())
        .catch((err) => console.warn('[payment-hold] release failed', err?.message || err));
    void releaseHolds();
    setInterval(() => {
      void releaseHolds();
    }, 60_000).unref();
  } else {
    console.log(`[cluster] worker ${instance}: HTTP only (schedulers on instance 0)`);
  }
});
