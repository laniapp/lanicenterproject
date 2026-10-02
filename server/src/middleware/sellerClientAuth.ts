import type { Request } from 'express';

/**
 * Seller auth client classification.
 *
 * Browser panel → HttpOnly cookie session only (__Host-lani_sess / lani_sess).
 * Flutter app   → Bearer JWT (and cookie if present).
 *
 * Never trust X-Client alone when UA looks like a browser — attackers can forge headers.
 * Native app signals must be present; ambiguous requests are treated as browser (cookie-only).
 */

export type SellerClientKind = 'flutter' | 'browser';

const FLUTTER_X_CLIENT = /lanicenter-supplier-flutter/i;
const FLUTTER_UA = /LaniSupplier\//i;
const DART_UA = /^Dart\//i;

/** Explicit native Supplier app (Flutter). */
export const isSellerFlutterClient = (req: Request): boolean => {
  const ua = String(req.get('user-agent') || '');
  const xClient = String(req.get('x-client') || '');
  if (FLUTTER_UA.test(ua) || DART_UA.test(ua)) return true;
  // X-Client alone is forgeable from DevTools — only trust with non-browser UA.
  if (FLUTTER_X_CLIENT.test(xClient) && !looksLikeBrowserUa(ua)) return true;
  return false;
};

const looksLikeBrowserUa = (ua: string) =>
  /Mozilla\/|Chrome\/|Safari\/|Firefox\/|Edg\/|OPR\//i.test(ua);

/** Web panel / curl / spoofed clients → cookie session only. */
export const isSellerBrowserClient = (req: Request): boolean => !isSellerFlutterClient(req);

export const sellerClientKind = (req: Request): SellerClientKind =>
  isSellerFlutterClient(req) ? 'flutter' : 'browser';

/**
 * Strip token-in-URL and forged Bearer for browser clients.
 * Mutates req so downstream auth never sees them.
 */
export const stripBrowserTokenBypass = (req: Request): void => {
  if (!isSellerBrowserClient(req)) return;

  if (req.query && 'access_token' in (req.query as object)) {
    try {
      delete (req.query as any).access_token;
    } catch {
      /* ignore */
    }
  }

  const auth = String(req.headers.authorization || '');
  if (/^Bearer\s+\S+/i.test(auth)) {
    delete (req.headers as any).authorization;
  }
};

export const browserTokenRejectedBody = () => ({
  error: 'Browser sessions must use a secure cookie. Token auth is not allowed.',
  errorKey: 'err_browser_cookie_only'
});
