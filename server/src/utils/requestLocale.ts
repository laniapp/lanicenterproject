import type { Request } from 'express';
import { resolveUiLocale, type UiLocale } from '../services/kurdishDialects.js';

/** Legacy 3-way type kept for older callers; prefer UiLocale. */
export type AppLocale = 'ckb' | 'en' | 'ar';

export type StorefrontLocale = UiLocale;

/** Buyer apps send Accept-Language. Default is Kurdish Sorani. */
export function requestLocale(
  req:
    | Request
    | {
        headers?: Record<string, unknown>;
        query?: Record<string, unknown>;
        language?: string;
      }
    | null
    | undefined
): AppLocale {
  const full = requestUiLocale(req);
  if (full === 'en' || full === 'ar' || full === 'ckb') return full;
  // Map extended Kurdish UIs to nearest legacy bucket for old templates.
  if (full === 'kmr') return 'en'; // Latin script pages often fall back via EN layout
  return 'ckb';
}

export function requestUiLocale(
  req:
    | Request
    | {
        headers?: Record<string, unknown>;
        query?: Record<string, unknown>;
        language?: string;
        body?: Record<string, unknown>;
      }
    | null
    | undefined
): UiLocale {
  const q = String(
    (req as any)?.query?.lng ||
      (req as any)?.query?.lang ||
      (req as any)?.body?.locale ||
      ''
  ).toLowerCase();
  if (q) return resolveUiLocale(q);
  const lang = String((req as any)?.language || '').toLowerCase();
  if (lang) return resolveUiLocale(lang);
  const hdr = String((req as any)?.headers?.['accept-language'] || '').toLowerCase();
  for (const part of hdr.split(',')) {
    const token = part.split(';')[0]?.trim() || '';
    if (token) return resolveUiLocale(token);
  }
  return 'ckb';
}
