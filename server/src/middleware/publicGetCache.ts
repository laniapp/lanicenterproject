/**
 * Short TTL in-memory cache for public GET JSON responses.
 * Per-process (PM2 cluster each has its own map — still cuts DB load a lot).
 */
import type { Request, Response, NextFunction } from 'express';
import { cacheService } from './cache.js';
import { ENV } from '../config/env.js';

type KeyFn = (req: Request) => string | null;

function publicGetCacheEnabled(): boolean {
  const flag = String(ENV.PUBLIC_GET_CACHE ?? process.env.PUBLIC_GET_CACHE ?? '1')
    .trim()
    .toLowerCase();
  return flag !== '0' && flag !== 'false' && flag !== 'off';
}

/** Stable cache key from selected query params (sorted). */
export function queryCacheKey(prefix: string, req: Request, keys: string[]): string {
  const parts = keys
    .map((k) => {
      const v = req.query[k];
      if (v == null || v === '') return '';
      return `${k}=${Array.isArray(v) ? v.join(',') : String(v)}`;
    })
    .filter(Boolean)
    .sort();
  return `${prefix}:${parts.join('&') || 'default'}`;
}

/**
 * Cache successful JSON bodies for public browse GETs.
 * Sets Cache-Control for browsers + Cloudflare (s-maxage).
 */
export function shortPublicGetCache(ttlMs: number, keyFn: KeyFn, sMaxAgeSec?: number) {
  const browserSec = Math.max(5, Math.floor(ttlMs / 1000));
  const cdnSec = sMaxAgeSec ?? browserSec * 2;

  return (req: Request, res: Response, next: NextFunction) => {
    if (!publicGetCacheEnabled() || req.method !== 'GET') return next();
    const key = keyFn(req);
    if (!key) return next();

    const hit = cacheService.get<{ status: number; body: unknown }>(key);
    if (hit) {
      res.setHeader('X-Cache', 'HIT');
      res.setHeader(
        'Cache-Control',
        `public, max-age=${browserSec}, s-maxage=${cdnSec}, stale-while-revalidate=30`
      );
      return res.status(hit.status || 200).json(hit.body);
    }

    const origJson = res.json.bind(res);
    (res as any).json = (body: unknown) => {
      const status = res.statusCode || 200;
      if (status >= 200 && status < 400) {
        cacheService.set(key, { status, body }, ttlMs);
        res.setHeader('X-Cache', 'MISS');
        res.setHeader(
          'Cache-Control',
          `public, max-age=${browserSec}, s-maxage=${cdnSec}, stale-while-revalidate=30`
        );
      }
      return origJson(body);
    };
    return next();
  };
}
