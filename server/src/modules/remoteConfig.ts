import type { Request, Response } from 'express';
import { prisma } from '../db.js';

const KEYS = ['apiBase', 'siteBase', 'releasesHost'] as const;
type RemoteKey = (typeof KEYS)[number];

const isRemoteKey = (key: string): key is RemoteKey =>
  (KEYS as readonly string[]).includes(key);

/** Public https origin only. No user, password, or path. */
export const cleanRemoteUrl = (raw: unknown): string | null => {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 200) return null;
  let uri: URL;
  try {
    uri = new URL(trimmed);
  } catch {
    return null;
  }
  if (uri.protocol !== 'https:') return null;
  if (uri.username || uri.password) return null;
  if (!uri.hostname) return null;
  return uri.origin;
};

const readConfig = async () => {
  const rows = await prisma.appRemoteConfig.findMany();
  const out: Record<string, string> = {};
  for (const row of rows) {
    if (isRemoteKey(row.key)) out[row.key] = row.value;
  }
  return out;
};

export const getRemoteConfig = async (_req: Request, res: Response) => {
  try {
    return res.json(await readConfig());
  } catch {
    return res.status(500).json({ error: 'Could not read app connection', errorKey: 'err_remote_config_read' });
  }
};

export const saveRemoteConfig = async (req: Request, res: Response) => {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return res.status(400).json({ error: 'Invalid body', errorKey: 'err_invalid_body' });
  }
  const record = body as Record<string, unknown>;
  const updates: { key: RemoteKey; value: string }[] = [];
  for (const key of KEYS) {
    if (!(key in record)) continue;
    const value = cleanRemoteUrl(record[key]);
    if (!value) {
      return res.status(400).json({
        error: 'Use an https address with no path',
        errorKey: 'err_remote_config_url'
      });
    }
    updates.push({ key, value });
  }
  if (updates.length === 0) {
    return res.status(400).json({ error: 'Nothing to save', errorKey: 'err_remote_config_empty' });
  }
  try {
    for (const row of updates) {
      await prisma.appRemoteConfig.upsert({
        where: { key: row.key },
        create: { key: row.key, value: row.value },
        update: { value: row.value }
      });
    }
    return res.json(await readConfig());
  } catch {
    return res.status(500).json({ error: 'Could not save app connection', errorKey: 'err_remote_config_save' });
  }
};
