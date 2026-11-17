import type { Request, Response, NextFunction } from 'express';
import { ENV } from '../config/env.js';
import { isOperatorApiHost } from '../modules/remoteConfig.js';
import { isDigitalAssetLinksPath } from '../config/androidAssetLinks.js';
import { isSupportPublicHost } from './supportChatProxy.js';

export type HostRole = 'api' | 'sellers' | 'staff' | 'docs' | 'root' | 'app' | 'download' | 'any';

export const normalizeHost = (raw: string) =>
  String(raw || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');

export const listHosts = (raw: string) =>
  String(raw || '')
    .split(',')
    .map((s) => normalizeHost(s))
    .filter(Boolean);

export function resolveHostRole(hostname: string): HostRole {
  const host = normalizeHost(hostname);
  if (!host) return 'any';
  if (listHosts(ENV.HOST_API).includes(host)) return 'api';
  if (listHosts(ENV.HOST_DOWNLOAD).includes(host)) return 'download';
  if (listHosts(ENV.HOST_STAFF).includes(host)) return 'staff';
  if (listHosts(ENV.HOST_SELLERS).includes(host)) return 'sellers';
  if (listHosts(ENV.HOST_DOCS).includes(host)) return 'docs';
  // Mobile store (m.*) shares the customer storefront surface with app.*.
  if (listHosts(ENV.HOST_MOBILE).includes(host)) return 'app';
  if (listHosts(ENV.HOST_APP).includes(host)) return 'app';
  if (listHosts(ENV.HOST_ROOT).includes(host)) return 'root';
  return 'any';
}

const isLoopbackHost = (host: string) =>
  host === 'localhost' || host === '127.0.0.1' || host === '::1' || host.endsWith('.localhost');

/** First host in each HOST_* CSV is canonical; remaining hosts are aliases. */
export function buildHostAliasMap(): Map<string, string> {
  const map = new Map<string, string>();
  for (const raw of [ENV.HOST_SELLERS, ENV.HOST_STAFF, ENV.HOST_APP]) {
    const hosts = listHosts(raw);
    if (hosts.length < 2) continue;
    const canonical = hosts[0];
    for (const alias of hosts.slice(1)) {
      if (alias && alias !== canonical) map.set(alias, canonical);
    }
  }
  return map;
}

let cachedAliasMap: Map<string, string> | null = null;
let cachedKnownHosts: Set<string> | null = null;

export const getHostAliasMap = () => {
  if (!cachedAliasMap) cachedAliasMap = buildHostAliasMap();
  return cachedAliasMap;
};

/** Every hostname we intentionally serve (canonical + aliases + api/docs/root). */
export function getKnownHosts(): Set<string> {
  if (!cachedKnownHosts) {
    const set = new Set<string>();
    for (const raw of [
      ENV.HOST_API,
      ENV.HOST_DOWNLOAD,
      ENV.HOST_SELLERS,
      ENV.HOST_STAFF,
      ENV.HOST_DOCS,
      ENV.HOST_APP,
      ENV.HOST_MOBILE,
      ENV.HOST_ROOT
    ]) {
      for (const h of listHosts(raw)) set.add(h);
    }
    const pub = normalizeHost(ENV.PUBLIC_DOMAIN || '');
    if (pub) set.add(pub);
    cachedKnownHosts = set;
  }
  return cachedKnownHosts;
}

/** Test helper / hot-reload: drop cached alias map. */
export const resetHostAliasMapCache = () => {
  cachedAliasMap = null;
  cachedKnownHosts = null;
};

export function getCanonicalHost(hostname: string): string | null {
  const host = normalizeHost(hostname);
  if (!host || isLoopbackHost(host)) return null;
  return getHostAliasMap().get(host) || null;
}

/** Apex public zone, e.g. lanicenter.com from PUBLIC_DOMAIN / HOST_ROOT. */
export function getPublicZone(): string {
  const fromEnv = normalizeHost(ENV.PUBLIC_DOMAIN || '');
  if (fromEnv) return fromEnv;
  const root = listHosts(ENV.HOST_ROOT).find((h) => !h.startsWith('www.'));
  if (root) return root;
  const app = listHosts(ENV.HOST_APP)[0] || '';
  const i = app.indexOf('.');
  return i > 0 ? app.slice(i + 1) : '';
}

export function isUnknownPublicHost(hostname: string): boolean {
  const host = normalizeHost(hostname);
  if (!host || isLoopbackHost(host)) return false;
  if (getKnownHosts().has(host)) return false;
  const zone = getPublicZone();
  if (!zone) return false;
  return host === zone || host.endsWith(`.${zone}`);
}

/** Rewrite public `/ku` lang prefix to `/ckb` (path only). */
export function rewriteKuLangPath(pathname: string): string | null {
  const path = String(pathname || '');
  if (path === '/ku') return '/ckb';
  if (path === '/ku/') return '/ckb/';
  if (path.startsWith('/ku/')) return `/ckb/${path.slice(4)}`;
  return null;
}

const redirectStatus = (req: Request) => {
  const method = String(req.method || 'GET').toUpperCase();
  return method === 'GET' || method === 'HEAD' ? 301 : 308;
};

const requestProto = (req: Request) => {
  const protoHeader = String(req.headers['x-forwarded-proto'] || req.protocol || 'https')
    .split(',')[0]
    .trim();
  return protoHeader === 'http' ? 'http' : 'https';
};

/**
 * Early 301/308:
 * - known alias host → its canonical host (path+query kept)
 * - unknown *.PUBLIC_DOMAIN host → app root (customer main)
 * - `/ku…` → `/ckb…`
 * Skip when hostname is loopback (local dev).
 */
export function canonicalHostRedirect(req: Request, res: Response, next: NextFunction) {
  const rawHost = String(req.headers['x-forwarded-host'] || req.headers.host || req.hostname || '');
  const host = normalizeHost(rawHost);
  const pathOnly = req.path || '/';
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  const status = redirectStatus(req);
  const proto = requestProto(req);

  // Observatory requires the first hop from HTTP to be HTTPS on this same host.
  // A later alias redirect (www → apex) may follow. Skip loopback and ACME.
  const zone = getPublicZone();
  const onPublicZone = Boolean(zone) && (host === zone || host.endsWith(`.${zone}`));
  if (
    proto === 'http' &&
    onPublicZone &&
    !isLoopbackHost(host) &&
    !pathOnly.startsWith('/.well-known/acme-challenge')
  ) {
    return res.redirect(status, `https://${host}${pathOnly || '/'}${qs}`);
  }

  // Support desk / portal host (and gateway rewrite) must never bounce to app.*
  if ((req as any).laniSupportGateway || isSupportPublicHost(host) || isSupportPublicHost(rawHost)) {
    return next();
  }

  // App Links / passkeys: each claimed host must return 200 JSON (no host alias redirect).
  if (isDigitalAssetLinksPath(pathOnly)) {
    return next();
  }

  // Vulnerability disclosure file must stay on the host that was requested.
  if (pathOnly === '/.well-known/security.txt') {
    return next();
  }

  // Operator API hosts stay on this server. They are not public site names.
  if (isOperatorApiHost(host)) return next();

  // Random / unknown subdomain on our zone → customer app root only.
  if (!isLoopbackHost(host) && isUnknownPublicHost(host)) {
    const appHost = listHosts(ENV.HOST_APP)[0] || 'lanicenter.com';
    return res.redirect(status, `${proto}://${appHost}/`);
  }

  const canonical = !isLoopbackHost(host) ? getCanonicalHost(host) : null;
  const hostChanged = Boolean(canonical && canonical !== host);
  const newPath = rewriteKuLangPath(pathOnly);
  const pathChanged = Boolean(newPath && newPath !== pathOnly);

  if (!hostChanged && !pathChanged) return next();

  const finalPath = newPath || pathOnly;

  if (hostChanged && canonical) {
    return res.redirect(status, `${proto}://${canonical}${finalPath}${qs}`);
  }

  return res.redirect(status, `${finalPath}${qs}`);
}

const isStoreLanding = (role: HostRole) => role === 'app';
const isStaticAsset = (path: string) =>
  path.startsWith('/css') ||
  path.startsWith('/js') ||
  path.startsWith('/flags') ||
  path.startsWith('/uploads') ||
  path.startsWith('/staff/css') ||
  path.startsWith('/staff/js') ||
  path.startsWith('/staff/releases') ||
  path.startsWith('/seller/') ||
  path === '/favicon.png' ||
  path === '/favicon.ico' ||
  path === '/logo.png' ||
  path === '/logo-wordmark.png' ||
  path === '/logo-wordmark.svg' ||
  path === '/logo-wordmark-on-dark.png' ||
  path === '/guest-user-logo-LM.png' ||
  path === '/guest-user-logo-DM.png' ||
  path === '/guest-avatar-lm.png' ||
  path === '/guest-avatar-dm.png' ||
  path === '/default-store-logo-LM.png' ||
  path === '/default-store-logo-DM.png' ||
  path === '/default-store-logo.png' ||
  path === '/logo-png.png' ||
  path === '/icon-192.png' ||
  path === '/icon-512.png' ||
  path === '/apple-touch-icon.png' ||
  path === '/manifest.webmanifest';

/** Browser tab / document navigation — hide JSON API bodies (api.* parity). */
export function isBrowserDocumentNav(req: Request): boolean {
  const accept = String(req.headers.accept || '').toLowerCase();
  const firstAccept = accept.split(',')[0]?.trim() || '';
  const secMode = String(req.headers['sec-fetch-mode'] || '').toLowerCase();
  const secDest = String(req.headers['sec-fetch-dest'] || '').toLowerCase();
  return (
    firstAccept.startsWith('text/html') ||
    secMode === 'navigate' ||
    secDest === 'document'
  );
}

/**
 * Same-origin panel XHR/fetch/EventSource (admin.js / staff.js).
 * Address-bar hits, curl, and JSON viewers do not send sec-fetch-mode=cors|same-origin.
 * Also treat authenticated panel clients + SSE as UI fetches (Chrome QUIC/SSE can omit sec-fetch).
 */
function isUiFetch(req: Request): boolean {
  const secMode = String(req.headers['sec-fetch-mode'] || '').toLowerCase();
  if (secMode === 'cors' || secMode === 'same-origin' || secMode === 'no-cors') return true;

  const accept = String(req.headers.accept || '').toLowerCase();
  if (accept.includes('text/event-stream')) return true;
  // Customer storefront JS + seller admin JSON clients
  if (accept.includes('application/json') && String(req.headers['x-client'] || '').trim()) return true;

  // Panel fetch always sets these (see admin.js fetch wrapper).
  if (req.headers['bypass-tunnel-reminder'] || req.headers['ngrok-skip-browser-warning']) return true;

  return false;
}

/** Empty 404 — no branding, no JSON, no clues for casual probes. */
const hideApiSurface = (res: Response) => {
  res.removeHeader('X-Lani-Surface');
  res.removeHeader('X-Powered-By');
  return res.status(404).type('text/plain').send('');
};

/**
 * Headers that must exist even on early redirects (alias hosts, /ku → /ckb),
 * which run before helmet.
 */
const PERMISSIONS_POLICY = [
  'camera=()',
  'microphone=()',
  'geolocation=()',
  'payment=()',
  'usb=()',
  'bluetooth=()',
  'hid=()',
  'serial=()',
  'accelerometer=()',
  'gyroscope=()',
  'magnetometer=()',
  'display-capture=()',
  'browsing-topics=()',
  'interest-cohort=()',
].join(', ');

/** Catalog media is served from our hosts. Payment frames stay on their own list. */
const MEDIA_SRC = "'self' data: blob: https://api.lanicenter.com https://lanicenter.com https://www.lanicenter.com https://m.lanicenter.com";

const LOCKED_CSP = "default-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; object-src 'none'; script-src 'none'; style-src 'none'; img-src 'none'; connect-src 'none'";

export function earlySecurityHeaders(req: Request, res: Response, next: NextFunction) {
  res.removeHeader('X-Powered-By');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Permissions-Policy', PERMISSIONS_POLICY);
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  res.setHeader('X-Permitted-Cross-Domain-Policies', 'none');
  const fwdProto = String(req.headers['x-forwarded-proto'] || req.protocol || '')
    .split(',')[0]
    .trim()
    .toLowerCase();
  if (fwdProto === 'https' || req.secure) {
    res.setHeader('Strict-Transport-Security', 'max-age=63072000; includeSubDomains; preload');
  }
  next();
}

/** Apply stricter security headers per surface. */
export function securityHeadersByHost(req: Request, res: Response, next: NextFunction) {
  const rawHost = req.hostname || req.headers.host || '';
  const role = isOperatorApiHost(String(rawHost)) ? 'api' : resolveHostRole(rawHost);
  const path = req.path || '/';
  const isApiPath = path === '/api' || path === '/api/' || path.startsWith('/api/');

  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Permissions-Policy', PERMISSIONS_POLICY);
  res.setHeader('X-DNS-Prefetch-Control', 'off');
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
  res.setHeader('X-Permitted-Cross-Domain-Policies', 'none');

  const fwdProto = String(req.headers['x-forwarded-proto'] || req.protocol || '')
    .split(',')[0]
    .trim()
    .toLowerCase();
  if (fwdProto === 'https' || req.secure) {
    res.setHeader(
      'Strict-Transport-Security',
      'max-age=63072000; includeSubDomains; preload'
    );
  }

  // Cloudflare Web Analytics injects beacon.min.js at the edge.
  const cfInsights = 'https://static.cloudflareinsights.com https://cloudflareinsights.com';

  // Stay-on-site wallet iframes (FIB / FastPay / ZainCash / QI / AsiaPay).
  // Without frame-src, default-src 'self' blocks embeds → Brave/Chrome
  // "This content is blocked. Contact the site owner to fix the issue."
  const paymentFrameSrc = [
    "'self'",
    'https://fib.iq',
    'https://*.fib.iq',
    'https://fib.stage.fib.iq',
    'https://fib-stage.fib.iq',
    'https://*.fast-pay.iq',
    'https://fast-pay.iq',
    'https://*.zaincash.iq',
    'https://zaincash.iq',
    'https://*.asiapay.iq',
    'https://asiapay.iq',
    'https://*.qi.iq',
    'https://qi.iq',
    'https://api.lanicenter.com',
    'https://lanicenter.com',
    // Google Identity Services (buyer login.html)
    'https://accounts.google.com',
    'blob:',
    'data:',
  ].join(' ');
  const paymentFormAction = [
    "'self'",
    'https://fib.iq',
    'https://*.fib.iq',
    'https://*.fast-pay.iq',
    'https://*.zaincash.iq',
    'https://*.asiapay.iq',
    'https://*.qi.iq',
  ].join(' ');

  if (role === 'api') {
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    res.setHeader('Content-Security-Policy', "default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'");
    res.setHeader('X-Lani-Surface', 'api');
  } else if (role === 'staff') {
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('X-Lani-Surface', 'staff');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    res.setHeader('Content-Security-Policy', LOCKED_CSP);
  } else if (role === 'sellers') {
    res.setHeader('X-Lani-Surface', 'sellers');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    res.setHeader('Content-Security-Policy', LOCKED_CSP);
  } else if (role === 'docs') {
    res.setHeader('X-Frame-Options', 'SAMEORIGIN');
    res.setHeader('X-Lani-Surface', 'docs');
    res.setHeader(
      'Content-Security-Policy',
      `default-src 'self'; base-uri 'self'; form-action 'self'; frame-ancestors 'self'; object-src 'none'; img-src 'self' data: https:; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com data:; script-src 'self' ${cfInsights}; connect-src 'self' https://api.lanicenter.com ${cfInsights}`
    );
  } else if (role === 'download') {
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    res.setHeader('X-Lani-Surface', 'download');
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; base-uri 'self'; form-action 'self'; frame-ancestors 'none'; object-src 'none'; img-src 'self' data:; style-src 'self'; font-src 'self'; script-src 'none'; connect-src 'self'"
    );
  } else if (isStoreLanding(role)) {
    res.setHeader('X-Frame-Options', 'SAMEORIGIN');
    res.setHeader('X-Lani-Surface', role);
    res.setHeader(
      'Content-Security-Policy',
      [
        "default-src 'none'",
        "base-uri 'self'",
        `form-action ${paymentFormAction}`,
        "frame-ancestors 'self'",
        `frame-src ${paymentFrameSrc}`,
        `child-src ${paymentFrameSrc}`,
        "object-src 'none'",
        `img-src ${MEDIA_SRC}`,
        "style-src 'self' https://fonts.googleapis.com",
        "font-src 'self' https://fonts.gstatic.com data:",
        `script-src 'self' ${cfInsights} https://accounts.google.com`,
        `connect-src 'self' https://api.lanicenter.com https://accounts.google.com ${cfInsights}`,
        `media-src ${MEDIA_SRC}`,
        "worker-src 'self' blob:",
        "manifest-src 'self'",
      ].join('; ')
    );
  }

  (req as any).hostRole = role;
  next();
}

const goNotFound = (res: Response) => res.redirect(302, '/not-found');
/** Staff/sellers hosts are retired — bounce browsers to the unified download portal. */
const goStaffClosed = (res: Response) => {
  return res.redirect(302, 'https://download.lanicenter.com/');
};

/** Preserve path when bouncing SSO/binary routes to download.*. */
const goDownloadHost = (req: Request, res: Response) => {
  const q = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  const path = req.path || '/';
  return res.redirect(302, `https://download.lanicenter.com${path === '/' ? '/' : path}${q}`);
};

/**
 * Host gates:
 * - api.*     → JSON /api for apps only; browser tabs → plain 404
 * - staff.*   → UI + /api/platform* (+ translations) via panel fetch only;
 *               address-bar /api → redirect /not-found
 * - sellers.* → seller panel fetch may use /api; address-bar /api → /not-found
 *               (public API surface is api.lanicenter.com)
 * - docs.*    → seller docs (EN / CKB / AR)
 * - app.* / root/www → HTML store landing + APK download
 */
const SECURITY_TXT = [
  'Contact: mailto:contact@lanicenter.com',
  'Expires: 2027-11-02T00:00:00.000Z',
  'Preferred-Languages: ckb, ar, en',
  'Canonical: https://lanicenter.com/.well-known/security.txt',
  'Policy: https://lanicenter.com/privacy',
  ''
].join('\n');

export function hostSurfaceGate(req: Request, res: Response, next: NextFunction) {
  // Let CORS middleware answer OPTIONS; never hide preflight behind 404.
  if (req.method === 'OPTIONS') return next();

  const rawHost = req.hostname || req.headers.host || '';
  const role: HostRole = (req as any).hostRole
    || (isOperatorApiHost(String(rawHost)) ? 'api' : resolveHostRole(rawHost));
  const path = req.path || '/';

  if (path === '/.well-known/security.txt') {
    res.setHeader('Cache-Control', 'public, max-age=3600');
    return res.status(200).type('text/plain; charset=utf-8').send(SECURITY_TXT);
  }

  if (role === 'any') return next();

  if (role === 'root') {
    // DAL / AASA must stay on apex — Android verification rejects cross-host redirects.
    if (isDigitalAssetLinksPath(path)) {
      return next();
    }
    const appHost = listHosts(ENV.HOST_APP)[0] || 'lanicenter.com';
    const dest = `https://${appHost}${path === '/' ? '' : path}${req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : ''}`;
    return res.redirect(302, dest);
  }

  if (isStoreLanding(role)) {
    if (isDigitalAssetLinksPath(path)) {
      return next();
    }
    // Binaries only on download.* — bounce store /download* there.
    if (path === '/download' || path.startsWith('/download/')) {
      return goDownloadHost(req, res);
    }
    // Same-origin storefront API + media for the customer website (UI fetch only).
    if (
      path.startsWith('/api/storefront') ||
      path.startsWith('/api/support') ||
      path.startsWith('/uploads/')
    ) {
      if (!isUiFetch(req) || isBrowserDocumentNav(req)) {
        return goNotFound(res);
      }
      return next();
    }
    const storePages = new Set([
      '/',
      '',
      '/not-found',
      '/search',
      '/search.html',
      '/shop',
      '/shop.html',
      '/product',
      '/product.html',
      '/cart',
      '/cart.html',
      '/checkout',
      '/checkout.html',
      '/account',
      '/account.html',
      '/login',
      '/login.html',
      '/register',
      '/register.html',
      '/wishlist',
      '/wishlist.html',
      '/orders',
      '/orders.html',
      '/order',
      '/order.html',
      '/notifications',
      '/notifications.html',
      '/addresses',
      '/addresses.html',
      '/categories',
      '/categories.html',
      '/chat',
      '/chat/',
      '/chat.html',
      '/live-support',
      '/live-support/',
      '/live-support.html',
      '/suppliers',
      '/suppliers.html',
      '/supplier',
      '/supplier.html',
      '/deals',
      '/deals.html',
      '/marketplace',
      '/marketplace.html',
      '/rfq',
      '/rfq.html',
      '/privacy',
      '/privacy/',
      '/privacy.html',
      '/privacy-policy',
      '/privacy-policy/',
      '/privacy-policy.html',
      '/join',
      '/join.html',
      '/testers',
      '/testers.html',
      '/terms',
      '/terms/',
      '/terms.html',
      '/rules',
      '/rules/',
      '/rules.html',
      '/returns',
      '/returns/',
      '/returns.html',
      '/sell',
      '/sell/',
      '/sell.html',
      '/delete-account',
      '/delete-account/',
      '/delete-account.html',
      '/robots.txt',
      '/sitemap.xml',
      '/support-chat.html',
      '/support',
      '/support/',
      '/contact',
      '/contact/',
      '/help',
      '/help/'
    ]);
    const ok =
      storePages.has(path) ||
      path.startsWith('/help/') ||
      path.startsWith('/support-site/') ||
      // NO public /support-agent on app.* (staff only on support.*)
      path.startsWith('/releases/') ||
      path.startsWith('/css/') ||
      path.startsWith('/js/') ||
      path.startsWith('/img/') ||
      path.startsWith('/store-assets/') ||
      path.startsWith('/fonts/') ||
      path.startsWith('/email/') ||
      path === '/email' ||
      path === '/favicon.png' ||
      path === '/favicon.ico' ||
      path === '/logo.png' ||
      path === '/logo-wordmark.png' ||
      path === '/logo-wordmark.svg' ||
      path === '/logo-wordmark-on-dark.png' ||
      path === '/guest-user-logo-LM.png' ||
      path === '/guest-user-logo-DM.png' ||
      path.startsWith('/brand/') ||
      path === '/guest-avatar-lm.png' ||
      path === '/guest-avatar-dm.png' ||
      path === '/default-store-logo-LM.png' ||
      path === '/default-store-logo-DM.png' ||
      path === '/default-store-logo.png' ||
      path === '/icon-192.png' ||
      path === '/icon-512.png' ||
      path === '/apple-touch-icon.png' ||
      path === '/manifest.webmanifest';
    if (!ok) return goNotFound(res);
    return next();
  }

  if (role === 'api') {
    const accept = String(req.headers.accept || '').toLowerCase();
    const xClient = String(req.headers['x-client'] || '').trim();
    const hasAuth = Boolean(String(req.headers.authorization || '').trim());
    const wantsJson = accept.includes('application/json');
    const isWebhook =
      (path.startsWith('/api/payments/') &&
        (path.includes('/webhook') ||
          path.includes('/ipn') ||
          path.includes('/callback') ||
          path.includes('/return'))) ||
      path === '/api/webhooks/inbound-email';

    // Digital Asset Links for passkeys (Android Credential Manager may probe RP).
    if (
      path === '/.well-known/assetlinks.json' ||
      path === '/.well-known/apple-app-site-association'
    ) {
      return next();
    }

    // Wallet redirects (ZainCash etc.) open this URL in an in-app WebView with
    // Accept: text/html — must reach the callback handler, not hideApiSurface.
    if (isWebhook) {
      return next();
    }

    // Browsers opening the URL in a tab → hide the API surface.
    // KYC media must never open as a document on api.* (in-app / Bearer only).
    if (isBrowserDocumentNav(req)) {
      return hideApiSurface(res);
    }
    if (path === '/' || path === '' || path === '/api' || path === '/api/') {
      return hideApiSurface(res);
    }
    // Media + push only — no favicon/login chrome on the API host.
    const ok =
      path.startsWith('/api/') ||
      path.startsWith('/ntfy/') ||
      path === '/ntfy' ||
      path.startsWith('/uploads/') ||
      path === '/default-store-logo-LM.png' ||
      path === '/default-store-logo-DM.png' ||
      path === '/default-store-logo.png';
    if (!ok) {
      return hideApiSurface(res);
    }
    // Push stream is allowed only for an app topic, never the web UI or health.
    if (path === '/ntfy' || path.startsWith('/ntfy/')) {
      if (!/^\/ntfy\/lani-[bs]-[A-Za-z0-9_-]{8,80}\/(sse|json|ws)$/.test(path)) {
        return hideApiSurface(res);
      }
      return next();
    }
    // Health is for the apps (they send X-Client). A bare probe gets nothing.
    if (req.method === 'GET' && path === '/api/health') {
      if (!xClient && !hasAuth) return hideApiSurface(res);
      return next();
    }
    // App / JSON clients only (Flutter sends Accept: application/json + X-Client).
    // Bare browser/curl probes see an empty 404.
    if (path.startsWith('/api/') && !isWebhook && !wantsJson && !xClient && !hasAuth) {
      return hideApiSurface(res);
    }
    return next();
  }

  if (role === 'docs') {
    const ok =
      path === '/' ||
      path === '' ||
      path === '/not-found' ||
      path.startsWith('/css/') ||
      path.startsWith('/js/') ||
      path.startsWith('/flags/') ||
      path === '/favicon.png' ||
      path === '/logo.png' ||
      path === '/logo-wordmark.png' ||
      path === '/logo-wordmark.svg' ||
      path === '/logo-wordmark-on-dark.png' ||
      (req.method === 'GET' && path === '/api/health');
    if (!ok) {
      if (path.startsWith('/api/')) {
        return res.status(404).json({
          error: 'Docs host only allows GET /api/health. Use api.lanicenter.com for APIs.',
          errorKey: 'err_docs_host_only'
        });
      }
      return goNotFound(res);
    }
    return next();
  }

  /** Unified install / Play / tester-join host (download.lanicenter.com). */
  if (role === 'download') {
    const ok =
      path === '/' ||
      path === '' ||
      path === '/not-found' ||
      path === '/join' ||
      path === '/join.html' ||
      path === '/testers' ||
      path === '/testers.html' ||
      path.startsWith('/go/') ||
      path === '/go' ||
      path.startsWith('/install/') ||
      path === '/install' ||
      path.startsWith('/dl/') ||
      path === '/dl' ||
      path.startsWith('/download') ||
      path.startsWith('/releases') ||
      path.startsWith('/seller/releases') ||
      path.startsWith('/staff/releases') ||
      path === '/favicon.png' ||
      path === '/favicon.ico' ||
      path === '/logo.png' ||
      path === '/store-assets/css/landing.css' ||
      (req.method === 'GET' && path === '/api/health');
    if (!ok) return goNotFound(res);
    return next();
  }

  if (role === 'staff') {
    if (isDigitalAssetLinksPath(path)) {
      return next();
    }
    // Legacy ops host: redirect SSO/binaries to download.*; keep version JSON for updaters.
    if (path.startsWith('/login/staff') || path.startsWith('/signin/staff') || path === '/signin') {
      return goStaffClosed(res);
    }

    if (
      path === '/' ||
      path === '' ||
      path === '/login' ||
      path === '/downloads' ||
      path.startsWith('/downloads/') ||
      path.startsWith('/install/') ||
      path === '/install' ||
      path.startsWith('/go/') ||
      path === '/go' ||
      path.startsWith('/dl/') ||
      path === '/dl' ||
      path.startsWith('/download')
    ) {
      return path === '/' || path === '' || path === '/login' || path === '/downloads' || path.startsWith('/downloads/')
        ? goStaffClosed(res)
        : goDownloadHost(req, res);
    }

    if (path === '/not-found' || (req.method === 'GET' && path === '/api/health')) {
      return next();
    }

    // Version JSON for updaters only — never APK/exe under /staff/releases.
    if (path.startsWith('/staff/releases/') && /\/(apk|desktop|app)-version\.json$/i.test(path)) {
      return next();
    }

    if (path.startsWith('/staff/releases') || path.startsWith('/releases')) {
      return goStaffClosed(res);
    }

    if (path.startsWith('/api/') || path === '/api' || path === '/api/') {
      if (!isUiFetch(req) || isBrowserDocumentNav(req)) {
        return goNotFound(res);
      }
      const apiOk =
        path.startsWith('/api/platform') ||
        path.startsWith('/api/translations');
      if (!apiOk) {
        return hideApiSurface(res);
      }
      return next();
    }

    if (isStaticAsset(path) || path.startsWith('/brand/')) {
      return next();
    }

    // Former panel / website paths → download portal
    if (
      path.startsWith('/staff') ||
      path.startsWith('/dashboard') ||
      path.startsWith('/products') ||
      path.startsWith('/orders') ||
      path.startsWith('/settings') ||
      path.startsWith('/categories') ||
      path.startsWith('/admins') ||
      path.startsWith('/roles') ||
      path.startsWith('/platform')
    ) {
      return goStaffClosed(res);
    }

    return goNotFound(res);
  }

  if (role === 'sellers') {
    if (isDigitalAssetLinksPath(path)) {
      return next();
    }
    // Legacy ops host: redirect SSO/binaries to download.*; keep version JSON for updaters.
    if (
      path.startsWith('/login/staff') ||
      path.startsWith('/signin/staff') ||
      path === '/signin' ||
      path === '/' ||
      path === '' ||
      path === '/login' ||
      path.startsWith('/install/') ||
      path === '/install' ||
      path.startsWith('/go/') ||
      path === '/go' ||
      path.startsWith('/dl/') ||
      path === '/dl' ||
      path.startsWith('/download')
    ) {
      return path === '/' ||
        path === '' ||
        path === '/login' ||
        path.startsWith('/login/') ||
        path.startsWith('/signin')
        ? goStaffClosed(res)
        : goDownloadHost(req, res);
    }
    if (path === '/platform' || path.startsWith('/platform/')) {
      return goNotFound(res);
    }
    if (path === '/not-found' || (req.method === 'GET' && path === '/api/health')) {
      return next();
    }
    if (path.startsWith('/seller/releases/') && /\/(apk|desktop|app)-version\.json$/i.test(path)) {
      return next();
    }
    if (path.startsWith('/seller/releases') || path.startsWith('/releases')) {
      return goStaffClosed(res);
    }
    if (path.startsWith('/api/') || path === '/api' || path === '/api/') {
      if (!isUiFetch(req) || isBrowserDocumentNav(req)) {
        return goNotFound(res);
      }
      if (path.startsWith('/api/platform')) {
        return goNotFound(res);
      }
      return next();
    }
    if (isStaticAsset(path) || path.startsWith('/brand/')) {
      return next();
    }
    return goStaffClosed(res);
  }

  return next();
}
