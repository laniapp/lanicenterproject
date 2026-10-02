import type { Request, Response, NextFunction } from 'express';
import { ENV } from '../config/env.js';
import { isDigitalAssetLinksPath } from '../config/androidAssetLinks.js';
import { listHosts, normalizeHost, resolveHostRole } from './hostSurface.js';
import {
  DEVICE_SITE_COOKIE,
  detectDeviceFromHeaders,
  type DeviceInfo
} from '../utils/deviceDetect.js';

const requestProto = (req: Request) => {
  const protoHeader = String(req.headers['x-forwarded-proto'] || req.protocol || 'https')
    .split(',')[0]
    .trim();
  return protoHeader === 'http' ? 'http' : 'https';
};

export const mobileHostCanonical = () =>
  listHosts(ENV.HOST_MOBILE)[0] || 'm.lanicenter.com';

export const desktopStoreHost = () => listHosts(ENV.HOST_APP)[0] || 'lanicenter.com';

const isStoreSurfaceHost = (host: string) => {
  const role = resolveHostRole(host);
  if (role === 'app' || role === 'root') return true;
  return listHosts(ENV.HOST_MOBILE).includes(host);
};

const setOverrideCookie = (res: Response, value: 'desktop' | 'mobile') => {
  const maxAge = 30 * 24 * 60 * 60;
  res.append(
    'Set-Cookie',
    `${DEVICE_SITE_COOKIE}=${value}; Max-Age=${maxAge}; Path=/; Domain=.lanicenter.com; SameSite=Lax; Secure`
  );
};

/**
 * Facebook-style m.* negotiation:
 * - Phones on desktop store hosts → https://m.lanicenter.com{path}
 * - Non-phones on m.* → desktop canonical host
 * - ?m2w=1 / ?force_desktop=1 sticky desktop; ?force_mobile=1 sticky mobile
 *
 * Attaches req.laniDevice for downstream (APK chrome hints / HTML).
 */
export function mobileHostRedirect(req: Request, res: Response, next: NextFunction) {
  const rawHost = String(req.headers['x-forwarded-host'] || req.headers.host || req.hostname || '');
  const host = normalizeHost(rawHost);
  const pathOnly = req.path || '/';
  const method = String(req.method || 'GET').toUpperCase();

  // Advertise Client Hints on store hosts only (Facebook-style negotiation).
  if (isStoreSurfaceHost(host)) {
    res.setHeader('Accept-CH', 'Sec-CH-UA-Mobile, Sec-CH-UA-Platform');
    res.setHeader('Critical-CH', 'Sec-CH-UA-Mobile, Sec-CH-UA-Platform');
    res.setHeader('Vary', 'Sec-CH-UA-Mobile, Sec-CH-UA-Platform, User-Agent');
  }

  const q = req.query as Record<string, unknown>;
  if (String(q.m2w || '') === '1' || String(q.force_desktop || '') === '1') {
    setOverrideCookie(res, 'desktop');
  } else if (String(q.force_mobile || '') === '1') {
    setOverrideCookie(res, 'mobile');
  }

  const info: DeviceInfo = detectDeviceFromHeaders({
    headers: req.headers as Record<string, unknown>,
    query: q
  });
  (req as any).laniDevice = info;
  res.setHeader('X-Lani-Device', info.device);
  res.setHeader('X-Lani-Platform', info.platform);
  res.setHeader('X-Lani-Show-Apk', info.showApk ? '1' : '0');

  if (method !== 'GET' && method !== 'HEAD') return next();
  if (isDigitalAssetLinksPath(pathOnly)) return next();
  if (pathOnly.startsWith('/api/') || pathOnly.startsWith('/uploads/')) return next();
  if (!host || !isStoreSurfaceHost(host)) return next();

  const mHost = mobileHostCanonical();
  const dHost = desktopStoreHost();
  const onMobileHost = listHosts(ENV.HOST_MOBILE).includes(host);
  const proto = requestProto(req);
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';

  // Strip one-shot override params from Location to avoid sticky query loops.
  const cleanQs = (() => {
    if (!qs) return '';
    try {
      const u = new URL(`https://x.local${qs}`);
      u.searchParams.delete('m2w');
      u.searchParams.delete('force_desktop');
      u.searchParams.delete('force_mobile');
      const s = u.searchParams.toString();
      return s ? `?${s}` : '';
    } catch {
      return qs;
    }
  })();

  if (info.preferMobileHost && !onMobileHost) {
    return res.redirect(302, `${proto}://${mHost}${pathOnly === '/' ? '/' : pathOnly}${cleanQs}`);
  }

  if (!info.preferMobileHost && onMobileHost) {
    return res.redirect(302, `${proto}://${dHost}${pathOnly === '/' ? '/' : pathOnly}${cleanQs}`);
  }

  return next();
}
