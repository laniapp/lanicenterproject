import type { Request } from 'express';

export type IpGeo = {
  ip: string;
  country: string;
  countryCode: string;
  city: string;
  region: string;
  label: string;
  isLocal: boolean;
};

const CACHE_TTL_MS = 12 * 60 * 60 * 1000;
const cache = new Map<string, { value: IpGeo; expiresAt: number }>();

const PRIVATE_IP_RE =
  /^(::1|localhost|127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[0-1])\.|fc00:|fe80:|::ffff:127\.|::ffff:10\.|::ffff:192\.168\.|::ffff:172\.(1[6-9]|2\d|3[0-1])\.)/i;

/** Normalize Express / proxy IPs (::ffff:1.2.3.4 → 1.2.3.4). */
export const normalizeIp = (raw: unknown) => {
  let ip = String(raw || '').trim();
  if (!ip) return '';
  if (ip.startsWith('::ffff:')) ip = ip.slice(7);
  // Strip IPv6 brackets if present
  if (ip.startsWith('[') && ip.includes(']')) {
    ip = ip.slice(1, ip.indexOf(']'));
  }
  return ip;
};

/** The TCP peer, ignoring forwarded headers a caller can set. */
export const isDirectLoopback = (req: Request) => {
  const ip = normalizeIp(req.socket?.remoteAddress || '');
  return ip === '127.0.0.1' || ip === '::1';
};

export const clientIp = (req: Request) => {
  // Prefer Cloudflare / edge headers when present (tunnel may omit X-Forwarded-For).
  const cf = String(req.headers['cf-connecting-ip'] || '').trim();
  const trueClient = String(req.headers['true-client-ip'] || '').trim();
  const forwarded = String(req.headers['x-forwarded-for'] || '')
    .split(',')[0]
    ?.trim();
  return normalizeIp(cf || trueClient || forwarded || req.ip || req.socket?.remoteAddress || '');
};

export const isPrivateIp = (ip: string) => {
  const n = normalizeIp(ip);
  if (!n) return true;
  return PRIVATE_IP_RE.test(n) || n === '0.0.0.0';
};

const localGeo = (ip: string): IpGeo => ({
  ip: normalizeIp(ip) || '127.0.0.1',
  country: 'Local',
  countryCode: '',
  city: '',
  region: '',
  label: 'Local',
  isLocal: true
});

const unknownGeo = (ip: string): IpGeo => ({
  ip: normalizeIp(ip),
  country: 'Unknown',
  countryCode: '',
  city: '',
  region: '',
  label: 'Unknown',
  isLocal: false
});

const buildLabel = (city: string, region: string, country: string) => {
  const parts = [city, region, country].filter(Boolean);
  // Prefer "City, Country" when both present; drop redundant region if same as city
  if (city && country) {
    if (region && region !== city && region !== country) return `${city}, ${region}, ${country}`;
    return `${city}, ${country}`;
  }
  return parts.join(', ') || country || 'Unknown';
};

/**
 * Automated IP geo lookup via ipapi.co, with ip-api.com fallback.
 * Never throws — returns Local / Unknown on failure.
 */
export const lookupIp = async (rawIp: unknown): Promise<IpGeo> => {
  const ip = normalizeIp(rawIp);
  if (!ip || isPrivateIp(ip)) return localGeo(ip || '127.0.0.1');

  const hit = cache.get(ip);
  if (hit && hit.expiresAt > Date.now()) return hit.value;

  const fromIpApiCo = async (): Promise<IpGeo | null> => {
    try {
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), 1400);
      const res = await fetch(`https://ipapi.co/${encodeURIComponent(ip)}/json/`, {
        signal: ctrl.signal,
        headers: { Accept: 'application/json' }
      });
      clearTimeout(timer);
      if (!res.ok) return null;
      const data = (await res.json()) as {
        error?: boolean;
        country_name?: string;
        country_code?: string;
        city?: string;
        region?: string;
      };
      if (data?.error) return null;
      const country = String(data.country_name || '').trim();
      if (!country) return null;
      const countryCode = String(data.country_code || '').trim().toUpperCase();
      const city = String(data.city || '').trim();
      const region = String(data.region || '').trim();
      return {
        ip,
        country,
        countryCode,
        city,
        region,
        label: buildLabel(city, region, country),
        isLocal: false
      };
    } catch {
      return null;
    }
  };

  const fromIpApiCom = async (): Promise<IpGeo | null> => {
    try {
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), 1400);
      const res = await fetch(
        `http://ip-api.com/json/${encodeURIComponent(ip)}?fields=status,country,countryCode,regionName,city`,
        { signal: ctrl.signal, headers: { Accept: 'application/json' } }
      );
      clearTimeout(timer);
      if (!res.ok) return null;
      const data = (await res.json()) as {
        status?: string;
        country?: string;
        countryCode?: string;
        regionName?: string;
        city?: string;
      };
      if (data?.status !== 'success') return null;
      const country = String(data.country || '').trim();
      if (!country) return null;
      const countryCode = String(data.countryCode || '').trim().toUpperCase();
      const city = String(data.city || '').trim();
      const region = String(data.regionName || '').trim();
      return {
        ip,
        country,
        countryCode,
        city,
        region,
        label: buildLabel(city, region, country),
        isLocal: false
      };
    } catch {
      return null;
    }
  };

  const value = (await fromIpApiCo()) || (await fromIpApiCom());
  if (value) {
    cache.set(ip, { value, expiresAt: Date.now() + CACHE_TTL_MS });
    return value;
  }

  const miss = unknownGeo(ip);
  cache.set(ip, { value: miss, expiresAt: Date.now() + 2 * 60_000 });
  return miss;
};

/** Compact fields safe to store on AuditLog.metadata */
export const geoToMetadata = (geo: IpGeo) => ({
  country: geo.country,
  countryCode: geo.countryCode,
  city: geo.city,
  region: geo.region,
  location: geo.label,
  ipLookupAt: new Date().toISOString()
});

export const locationFromMeta = (meta: Record<string, unknown> | null | undefined) => {
  if (!meta || typeof meta !== 'object') return '';
  const location = String(meta.location || '').trim();
  if (location) return location;
  const city = String(meta.city || '').trim();
  const country = String(meta.country || '').trim();
  if (city && country) return `${city}, ${country}`;
  return country || city || '';
};
