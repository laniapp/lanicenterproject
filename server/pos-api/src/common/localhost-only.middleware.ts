import type { Request, Response, NextFunction } from 'express';

const LOCAL_HOSTS = new Set(['127.0.0.1', 'localhost', '::1']);

/**
 * POS Nest listens on :3000 for localhost only.
 * Public access must go through api.lanicenter.com/api/pos (main API reverse proxy).
 */
export function localhostOnlyMiddleware(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  const host = String(req.hostname || req.headers.host || '')
    .split(':')[0]
    .trim()
    .toLowerCase();
  if (LOCAL_HOSTS.has(host)) {
    next();
    return;
  }
  res.status(410).json({
    error: 'pos_host_retired',
    message:
      'pos-api.lanicenter.com is retired. Use https://api.lanicenter.com/api/pos',
    publicUrl: 'https://api.lanicenter.com/api/pos',
  });
}
