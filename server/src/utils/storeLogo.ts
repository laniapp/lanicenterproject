// File: server/src/utils/storeLogo.ts
import { ENV } from '../config/env.js';
import { buyerPublicOrigin } from './publishedAppVersion.js';
import { signMediaAbsoluteUrl } from './signedMedia.js';

const DEFAULT_LOGO_PATH = '/default-store-logo-LM.png';

const mediaOrigin = () =>
  String(ENV.API_PUBLIC_URL || ENV.APP_URL || 'https://api.lanicenter.com').replace(/\/$/, '');

/** Brand default logos live on the buyer app host (not api.*). */
export function defaultStoreLogoUrl(): string {
  const app = buyerPublicOrigin() || 'https://lanicenter.com';
  return `${app}${DEFAULT_LOGO_PATH}`;
}

function isDefaultLogoPath(raw: string): boolean {
  const s = raw.trim().toLowerCase();
  return (
    s === DEFAULT_LOGO_PATH ||
    s.endsWith('default-store-logo-lm.png') ||
    s.endsWith('default-store-logo-dm.png') ||
    s.endsWith('default-store-logo.png')
  );
}

/**
 * Absolute store logo for buyer/supplier cards.
 * Uploads → signed API media URL; missing/default → app host static asset.
 */
export function resolveSellerLogoUrl(companyLogo: string | null | undefined): string {
  const raw = String(companyLogo || '').trim();
  if (!raw || isDefaultLogoPath(raw)) return defaultStoreLogoUrl();
  if (/^https?:\/\//i.test(raw) && !raw.includes('/uploads/')) {
    if (isDefaultLogoPath(raw)) return defaultStoreLogoUrl();
    return raw.split('?')[0];
  }
  return signMediaAbsoluteUrl(raw, mediaOrigin()) || defaultStoreLogoUrl();
}
