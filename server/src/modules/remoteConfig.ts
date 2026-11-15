import type { Request, Response } from 'express';
import { prisma } from '../db.js';

const URL_KEYS = ['apiBase', 'siteBase', 'releasesHost'] as const;
type UrlKey = (typeof URL_KEYS)[number];

/** Built in so the hidden host is accepted even before the database row loads. */
const BUILTIN_API_HOSTS = new Set([
  'api.lanicenter.com',
  'a7875de002df4a7161739b705ef433ec6.lanicenter.com'
]);

const configuredApiHosts = new Set<string>(BUILTIN_API_HOSTS);

const isUrlKey = (key: string): key is UrlKey =>
  (URL_KEYS as readonly string[]).includes(key);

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
  if (!uri.hostname || uri.hostname === 'localhost') return null;
  return uri.origin;
};

const hostOf = (origin: string): string | null => {
  try {
    return new URL(origin).hostname.toLowerCase();
  } catch {
    return null;
  }
};

const cleanPool = (raw: unknown): string[] | null => {
  let list: unknown = raw;
  if (typeof raw === 'string') {
    const trimmed = raw.trim();
    if (!trimmed) return [];
    try {
      list = JSON.parse(trimmed);
    } catch {
      list = trimmed.split(/[\s,]+/).filter(Boolean);
    }
  }
  if (!Array.isArray(list)) return null;
  if (list.length > 8) return null;
  const out: string[] = [];
  for (const item of list) {
    const url = cleanRemoteUrl(item);
    if (!url || out.includes(url)) return null;
    out.push(url);
  }
  return out;
};

const cleanSections = (raw: unknown): Record<string, string> | null => {
  let record: unknown = raw;
  if (typeof raw === 'string') {
    const trimmed = raw.trim();
    if (!trimmed) return {};
    try {
      record = JSON.parse(trimmed);
    } catch {
      return null;
    }
  }
  if (!record || typeof record !== 'object' || Array.isArray(record)) return null;
  const entries = Object.entries(record as Record<string, unknown>);
  if (entries.length > 12) return null;
  const out: Record<string, string> = {};
  for (const [key, value] of entries) {
    if (!/^[a-z][a-z0-9]{1,23}$/.test(key)) return null;
    const url = cleanRemoteUrl(value);
    if (!url) return null;
    out[key] = url;
  }
  return out;
};

const cleanMinutes = (raw: unknown): string | null => {
  const n = typeof raw === 'number' ? raw : Number(String(raw ?? '').trim());
  if (!Number.isInteger(n) || n < 5 || n > 1440) return null;
  return String(n);
};

const rememberHosts = (rows: { key: string; value: string }[]) => {
  const next = new Set<string>(BUILTIN_API_HOSTS);
  for (const row of rows) {
    if (row.key === 'apiBase' || row.key === 'siteBase' || row.key === 'releasesHost') {
      const host = hostOf(row.value);
      if (row.key === 'apiBase' && host) next.add(host);
      continue;
    }
    if (row.key === 'apiPool') {
      const pool = cleanPool(row.value);
      for (const origin of pool ?? []) {
        const host = hostOf(origin);
        if (host) next.add(host);
      }
    }
    if (row.key === 'sections') {
      const sections = cleanSections(row.value);
      for (const origin of Object.values(sections ?? {})) {
        const host = hostOf(origin);
        if (host) next.add(host);
      }
    }
  }
  configuredApiHosts.clear();
  for (const host of next) configuredApiHosts.add(host);
};

export const isOperatorApiHost = (hostname: string): boolean => {
  const host = String(hostname || '').split(',')[0].trim().toLowerCase().replace(/:\d+$/, '');
  return configuredApiHosts.has(host);
};

export const refreshOperatorApiHosts = async () => {
  try {
    const rows = await prisma.appRemoteConfig.findMany({ select: { key: true, value: true } });
    rememberHosts(rows);
  } catch {
    /* keep the last good set, including the built-in hidden host */
  }
};

const readConfig = async () => {
  const rows = await prisma.appRemoteConfig.findMany();
  rememberHosts(rows);
  const out: Record<string, string> = {};
  for (const row of rows) {
    if (
      isUrlKey(row.key) ||
      row.key === 'apiPool' ||
      row.key === 'sections' ||
      row.key === 'rotateMinutes'
    ) {
      out[row.key] = row.value;
    }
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
  const updates: { key: string; value: string }[] = [];
  for (const key of Object.keys(record)) {
    if (isUrlKey(key)) {
      const value = cleanRemoteUrl(record[key]);
      if (!value) {
        return res.status(400).json({
          error: 'Use an https address with no path',
          errorKey: 'err_remote_config_url'
        });
      }
      updates.push({ key, value });
      continue;
    }
    if (key === 'apiPool') {
      const pool = cleanPool(record[key]);
      if (!pool) {
        return res.status(400).json({
          error: 'The API list needs 1 to 8 https addresses',
          errorKey: 'err_remote_config_pool'
        });
      }
      updates.push({ key, value: JSON.stringify(pool) });
      continue;
    }
    if (key === 'sections') {
      const sections = cleanSections(record[key]);
      if (!sections) {
        return res.status(400).json({
          error: 'Each section needs a short name and an https address',
          errorKey: 'err_remote_config_sections'
        });
      }
      updates.push({ key, value: JSON.stringify(sections) });
      continue;
    }
    if (key === 'rotateMinutes') {
      const minutes = cleanMinutes(record[key]);
      if (!minutes) {
        return res.status(400).json({
          error: 'Rotation must be 5 to 1440 minutes',
          errorKey: 'err_remote_config_rotate'
        });
      }
      updates.push({ key, value: minutes });
    }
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
