/**
 * Facebook-style device class detection for store hosts.
 *
 * Priority (same idea as m.facebook.com negotiation):
 * 1. Explicit user override cookie / query (?m2w=1 desktop, ?force_mobile=1)
 * 2. Low-entropy UA Client Hints: Sec-CH-UA-Mobile + Sec-CH-UA-Platform
 * 3. Classic User-Agent tokens (phones / tablets / Android Mobile)
 *
 * Intentionally does NOT use viewport width — a narrow desktop window is still PC.
 */

export type DeviceClass = 'phone' | 'tablet' | 'pc';
export type DevicePlatform = 'android' | 'ios' | 'other';

export type DeviceInfo = {
  device: DeviceClass;
  platform: DevicePlatform;
  /** Prefer mobile surface (m.*) — phones only (not tablets), matching Facebook m. */
  preferMobileHost: boolean;
  /** Show direct APK install chrome — Android phone/tablet only. */
  showApk: boolean;
  source: 'override' | 'client-hints' | 'user-agent' | 'default';
};

const COOKIE_SITE = 'lani_site'; // desktop | mobile

const header = (req: { headers: Record<string, unknown> }, name: string) => {
  const raw = req.headers[name] ?? req.headers[name.toLowerCase()];
  if (Array.isArray(raw)) return String(raw[0] || '').trim();
  return String(raw || '').trim();
};

const parseCookie = (cookieHeader: string, key: string) => {
  const parts = String(cookieHeader || '').split(';');
  for (const part of parts) {
    const i = part.indexOf('=');
    if (i < 0) continue;
    const k = part.slice(0, i).trim();
    if (k === key) return decodeURIComponent(part.slice(i + 1).trim());
  }
  return '';
};

/** Sec-CH-UA-Mobile is a structured boolean: ?1 / ?0 */
const parseChMobile = (raw: string): boolean | null => {
  const v = raw.trim();
  if (!v) return null;
  if (v === '?1' || v === '1' || v.toLowerCase() === 'true') return true;
  if (v === '?0' || v === '0' || v.toLowerCase() === 'false') return false;
  return null;
};

const parseChPlatform = (raw: string): DevicePlatform | null => {
  const v = raw
    .trim()
    .replace(/\\"/g, '"')
    .replace(/^"+|"+$/g, '')
    .toLowerCase();
  if (!v) return null;
  if (v === 'android') return 'android';
  if (v === 'ios' || v === 'ipados') return 'ios';
  // Known desktop OS hints — not mobile app platforms.
  if (v === 'windows' || v === 'macos' || v === 'linux' || v === 'chrome os' || v === 'chromeos') {
    return 'other';
  }
  // Unknown / malformed hint → fall back to User-Agent.
  return null;
};

const isBotUa = (ua: string) =>
  /bot|crawl|spider|slurp|facebookexternalhit|preview|whatsapp|telegram|discord|linkedin|embedly|quora|pinterest|google-inspection|chrome-lighthouse|pagespeed|pingdom|yandex|baidu|semrush|ahrefs/i.test(
    ua
  );

export function detectDeviceFromHeaders(req: {
  headers: Record<string, unknown>;
  query?: Record<string, unknown>;
}): DeviceInfo {
  const ua = header(req, 'user-agent');
  const cookie = header(req, 'cookie');
  const q = req.query || {};

  const forceDesktop =
    String(q.m2w || '') === '1' ||
    String(q.force_desktop || '') === '1' ||
    parseCookie(cookie, COOKIE_SITE) === 'desktop';
  const forceMobile =
    String(q.force_mobile || '') === '1' || parseCookie(cookie, COOKIE_SITE) === 'mobile';

  if (forceDesktop) {
    return {
      device: 'pc',
      platform: 'other',
      preferMobileHost: false,
      showApk: false,
      source: 'override'
    };
  }
  if (forceMobile) {
    const platformHint =
      parseChPlatform(header(req, 'sec-ch-ua-platform')) ||
      (/android/i.test(ua) ? 'android' : /iphone|ipad|ipod|ios/i.test(ua) ? 'ios' : 'other');
    return {
      device: 'phone',
      platform: platformHint,
      preferMobileHost: true,
      showApk: platformHint === 'android',
      source: 'override'
    };
  }

  const chMobile = parseChMobile(header(req, 'sec-ch-ua-mobile'));
  const chPlatform = parseChPlatform(header(req, 'sec-ch-ua-platform'));

  // Classic UA — Facebook historically keyed off these tokens (not screen size).
  const uaPhone =
    /iphone|ipod|windows phone|blackberry|iemobile|opera mini|mobile safari/i.test(ua) ||
    (/android/i.test(ua) && /mobile/i.test(ua));
  const uaTablet =
    /ipad|tablet|kindle|silk|playbook/i.test(ua) || (/android/i.test(ua) && !/mobile/i.test(ua));
  const uaAndroid = /android/i.test(ua) || chPlatform === 'android';
  const uaIos =
    /iphone|ipad|ipod/i.test(ua) ||
    chPlatform === 'ios' ||
    // iPadOS desktop UA
    (/macintosh/i.test(ua) && /mobile/i.test(ua));

  let device: DeviceClass = 'pc';
  let platform: DevicePlatform = 'other';
  let source: DeviceInfo['source'] = 'default';

  if (chMobile !== null || chPlatform) {
    source = 'client-hints';
    platform = chPlatform || (uaAndroid ? 'android' : uaIos ? 'ios' : 'other');
    if (chMobile === true) {
      // Client Hints "mobile" is phone-oriented; Android tablets often send ?0.
      device = uaTablet && !uaPhone ? 'tablet' : 'phone';
    } else if (chMobile === false) {
      device = uaTablet ? 'tablet' : 'pc';
    } else {
      device = uaPhone ? 'phone' : uaTablet ? 'tablet' : 'pc';
    }
  } else if (ua) {
    source = 'user-agent';
    platform = uaAndroid ? 'android' : uaIos ? 'ios' : 'other';
    device = uaPhone ? 'phone' : uaTablet ? 'tablet' : 'pc';
  }

  // Bots: treat as desktop surface (no m. bounce) unless UA clearly smartphone crawler.
  if (isBotUa(ua) && !/mobile/i.test(ua)) {
    return {
      device: 'pc',
      platform: 'other',
      preferMobileHost: false,
      showApk: false,
      source
    };
  }

  const preferMobileHost = device === 'phone';
  const showApk = platform === 'android' && (device === 'phone' || device === 'tablet');

  return { device, platform, preferMobileHost, showApk, source };
}

export const DEVICE_SITE_COOKIE = COOKIE_SITE;
