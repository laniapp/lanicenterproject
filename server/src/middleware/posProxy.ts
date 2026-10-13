/**
 * Reverse-proxy to local Lani Center POS Nest API (:3000).
 * Public path only: https://api.lanicenter.com/api/pos/* → http://127.0.0.1:3000/*
 */
import type { IncomingMessage, ServerResponse } from 'http';
import http from 'http';
import type { Request, Response, NextFunction } from 'express';
import { ENV } from '../config/env.js';

function posUpstream(): { host: string; port: number } {
  try {
    const u = new URL(
      String(ENV.POS_API_ORIGIN || 'http://127.0.0.1:3000').trim() ||
        'http://127.0.0.1:3000'
    );
    return {
      host: u.hostname || '127.0.0.1',
      port: Number(u.port) || (u.protocol === 'https:' ? 443 : 80)
    };
  } catch {
    return { host: '127.0.0.1', port: 3000 };
  }
}

function proxyToPos(
  req: IncomingMessage,
  res: ServerResponse,
  targetPath: string
): void {
  const { host, port } = posUpstream();
  const headers: Record<string, string | string[] | undefined> = {
    ...req.headers,
    host: `${host}:${port}`
  };
  delete headers['accept-encoding'];

  const proxyReq = http.request(
    {
      hostname: host,
      port,
      path: targetPath,
      method: req.method,
      headers
    },
    (proxyRes) => {
      res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
      proxyRes.pipe(res);
    }
  );
  proxyReq.on('error', (err) => {
    console.warn('[pos-proxy]', err.message);
    if (!res.headersSent) {
      res.statusCode = 502;
      res.end('POS upstream unavailable');
    }
  });
  req.pipe(proxyReq);
}

function isRetiredPosHost(req: Request): boolean {
  const host = String(req.headers.host || '')
    .split(':')[0]
    .trim()
    .toLowerCase();
  return host === 'pos-api.lanicenter.com';
}

/** Retired host — permanent redirect to api.lanicenter.com/api/pos (remove DNS/tunnel ingress too). */
export function posApiHostRedirect(req: Request, res: Response, next: NextFunction) {
  if (!isRetiredPosHost(req)) return next();
  const path = req.path || '/';
  const qs = req.url?.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  let suffix = path === '/' ? '' : path;
  if (suffix.startsWith('/api/pos')) {
    suffix = suffix.slice('/api/pos'.length) || '';
  }
  const target = `https://api.lanicenter.com/api/pos${suffix}${qs}`;
  res.redirect(308, target);
}

/**
 * Allow API/POS clients; hide the Nest surface from casual browser navigations.
 * Flutter SyncApiClient historically sent only Content-Type (no Accept) on login
 * and no headers on health — those must not 404.
 */
export function isPosClientAllowed(req: Request): boolean {
  const accept = String(req.headers.accept || '').toLowerCase();
  const contentType = String(req.headers['content-type'] || '').toLowerCase();
  const xClient = String(req.headers['x-client'] || '').trim();
  const userAgent = String(req.headers['user-agent'] || '');
  const hasAuth = Boolean(String(req.headers.authorization || '').trim());
  const secMode = String(req.headers['sec-fetch-mode'] || '').toLowerCase();
  const secDest = String(req.headers['sec-fetch-dest'] || '').toLowerCase();
  const browserNav =
    accept.split(',')[0]?.trim().startsWith('text/html') ||
    secMode === 'navigate' ||
    secDest === 'document';
  if (browserNav) return false;
  // POS apps / Nest clients: JSON Accept/Content-Type, X-Client, UA, or Authorization.
  return (
    accept.includes('application/json') ||
    contentType.includes('application/json') ||
    Boolean(xClient) ||
    /LaniCenter-POS/i.test(userAgent) ||
    hasAuth
  );
}

/** Path prefix /api/pos → Nest root (strip /api/pos). */
export function posPathProxy(req: Request, res: Response, next: NextFunction) {
  const path = req.path || '';
  if (path !== '/api/pos' && !path.startsWith('/api/pos/')) return next();
  if (!isPosClientAllowed(req)) {
    res.removeHeader('X-Powered-By');
    return res.status(404).type('text/plain').send('');
  }
  let rest = path.slice('/api/pos'.length) || '/';
  if (!rest.startsWith('/')) rest = `/${rest}`;
  const qs = req.url?.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  proxyToPos(req, res, rest + qs);
}
