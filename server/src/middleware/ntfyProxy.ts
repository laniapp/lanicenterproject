/**
 * Reverse-proxy to local ntfy (Docker :2586).
 * - Host ntfy.lanicenter.com → full proxy (clean public URL)
 * - Path /ntfy/* on api.* → strip prefix then proxy
 */
import type { IncomingMessage, ServerResponse } from 'http';
import http from 'http';
import type { Request, Response, NextFunction } from 'express';
import { ENV } from '../config/env.js';

function ntfyUpstream(): { host: string; port: number } {
  try {
    const u = new URL(
      String(ENV.NTFY_BASE_URL || 'http://127.0.0.1:2586').trim() ||
        'http://127.0.0.1:2586'
    );
    return {
      host: u.hostname || '127.0.0.1',
      port: Number(u.port) || (u.protocol === 'https:' ? 443 : 80)
    };
  } catch {
    return { host: '127.0.0.1', port: 2586 };
  }
}

export function isNtfyPublicHost(hostHeader: string | undefined): boolean {
  const host = String(hostHeader || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');
  if (!host) return false;
  if (host === 'ntfy.lanicenter.com' || host.startsWith('ntfy.')) return true;
  const pub = String(ENV.NTFY_PUBLIC_URL || '').trim();
  if (!pub) return false;
  try {
    const u = new URL(pub);
    const path = String(u.pathname || '').replace(/\/+$/, '');
    // Path-based public URL (e.g. https://api…/ntfy) → use path proxy, not host proxy.
    if (path && path !== '/' && path !== '') return false;
    return Boolean(u.hostname && host === u.hostname.toLowerCase());
  } catch {
    return false;
  }
}

function proxyToNtfy(
  req: IncomingMessage,
  res: ServerResponse,
  targetPath: string
): void {
  const { host, port } = ntfyUpstream();
  const headers: Record<string, string | string[] | undefined> = {
    ...req.headers,
    host: `${host}:${port}`
  };
  // Avoid gzip on SSE streams from upstream when client expects event-stream.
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
    console.warn('[ntfy-proxy]', err.message);
    if (!res.headersSent) {
      res.statusCode = 502;
      res.end('ntfy upstream unavailable');
    }
  });
  req.pipe(proxyReq);
}

/** Early middleware: dedicated ntfy hostname → upstream root. */
export function ntfyHostProxy(req: Request, res: Response, next: NextFunction) {
  if (!isNtfyPublicHost(req.headers.host || req.hostname)) return next();
  const url = req.originalUrl || req.url || '/';
  proxyToNtfy(req, res, url);
}

/** Path prefix /ntfy on API/app hosts → upstream (strip /ntfy). */
export function ntfyPathProxy(req: Request, res: Response, next: NextFunction) {
  const path = req.path || '';
  if (path !== '/ntfy' && !path.startsWith('/ntfy/')) return next();
  let rest = path.slice('/ntfy'.length) || '/';
  if (!rest.startsWith('/')) rest = `/${rest}`;
  const qs = req.url?.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  proxyToNtfy(req, res, rest + qs);
}
