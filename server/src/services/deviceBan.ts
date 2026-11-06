/**
 * Blocks a phone or computer from buyer and supplier sign-in.
 * Stores SHA-256 only. The raw OS id is never written or logged.
 * Android uses ANDROID_ID, iPhone uses identifierForVendor, Mac uses the
 * hardware UUID, Windows uses the system device id, Linux uses machine-id.
 * The app install id is stored as a second key. IMEI is not collected.
 */
import crypto from 'crypto';
import type { Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { ENV } from '../config/env.js';
import { prisma } from '../db.js';
import { readOrgSecuritySession } from '../middleware/sessionCookies.js';

const PLATFORMS = new Set(['android', 'ios', 'macos', 'windows', 'linux', 'web']);
const ID_RE = /^[A-Za-z0-9._:-]{8,128}$/;
const HASH_RE = /^[a-f0-9]{64}$/;
const BROKEN_ANDROID = '9774d56d682e549c';
const MEMO_MS = 15_000;
const SEEN_MS = 60 * 60 * 1000;

type KeyKind = 'hardware' | 'install';

type DeviceKey = {
  hash: string;
  kind: KeyKind;
  platform: string | null;
};

type SeenAccount = { kind: 'buyer' | 'seller_staff'; id: string };

const bannedUntil = new Map<string, number>();
const clearUntil = new Map<string, number>();
const seenUntil = new Map<string, number>();
let tableMissing = false;

const sha256 = (value: string) => crypto.createHash('sha256').update(value).digest('hex');

const cleanId = (raw: string) => raw.replace(/[{}]/g, '').trim();

export function deviceKeysFromRequest(req: Request): DeviceKey[] {
  const keys: DeviceKey[] = [];
  const hardware = String(req.headers['x-hardware-id'] || '').trim();
  const colon = hardware.indexOf(':');
  let hardwarePlatform: string | null = null;
  if (colon > 0 && colon < 16) {
    const platform = hardware.slice(0, colon).toLowerCase();
    const id = cleanId(hardware.slice(colon + 1));
    const broken = platform === 'android' && id === BROKEN_ANDROID;
    if (PLATFORMS.has(platform) && ID_RE.test(id) && !broken) {
      hardwarePlatform = platform;
      keys.push({ hash: sha256(`${platform}:${id}`), kind: 'hardware', platform });
    }
  }
  const install = cleanId(String(req.headers['x-device-id'] || ''));
  if (ID_RE.test(install)) {
    keys.push({ hash: sha256(install), kind: 'install', platform: hardwarePlatform });
  }
  return keys;
}

function rememberableAccount(decoded: Record<string, unknown>): SeenAccount | null {
  const typ = String(decoded.typ || '');
  if (typ === 'platform') return null;
  if (typ === 'buyer') {
    const id = String(decoded.buyerId || '').trim();
    return id.length >= 8 && id.length <= 64 ? { kind: 'buyer', id } : null;
  }
  if (!typ) {
    const id = String(decoded.userId || '').trim();
    return id.length >= 8 && id.length <= 64 ? { kind: 'seller_staff', id } : null;
  }
  return null;
}

async function accountFromRequest(req: Request): Promise<SeenAccount | null> {
  const header = String(req.headers.authorization || '');
  if (header.startsWith('Bearer ')) {
    try {
      const decoded = jwt.verify(header.slice(7).trim(), ENV.JWT_SECRET, { algorithms: ['HS256'] });
      if (decoded && typeof decoded === 'object') {
        return rememberableAccount(decoded as Record<string, unknown>);
      }
    } catch {
      return null;
    }
    return null;
  }
  if (!req.headers.cookie) return null;
  try {
    const live = await readOrgSecuritySession(req);
    const id = String(live?.row?.sellerStaffId || '').trim();
    return id.length >= 8 && id.length <= 64 ? { kind: 'seller_staff', id } : null;
  } catch {
    return null;
  }
}

function markMissing(err: unknown) {
  const message = err instanceof Error ? err.message : String(err || '');
  if (message.includes('device_bans') || message.includes('seen_devices') || message.includes('42P01')) {
    tableMissing = true;
  }
}

export async function rejectBannedDevice(req: Request, res: Response): Promise<boolean> {
  if (tableMissing) return false;
  const keys = deviceKeysFromRequest(req);
  if (!keys.length) return false;
  const now = Date.now();
  const unknown: string[] = [];
  for (const key of keys) {
    if ((bannedUntil.get(key.hash) || 0) > now) {
      res.setHeader('Cache-Control', 'no-store');
      res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      return true;
    }
    if ((clearUntil.get(key.hash) || 0) <= now) unknown.push(key.hash);
  }
  if (!unknown.length) return false;
  try {
    const rows = await prisma.$queryRawUnsafe<{ keyHash: string }[]>(
      `SELECT "keyHash" FROM device_bans WHERE "isActive" = true AND "keyHash" = ANY($1::text[])`,
      unknown
    );
    const hits = new Set(rows.map((row) => row.keyHash));
    const until = now + MEMO_MS;
    for (const hash of unknown) {
      if (hits.has(hash)) bannedUntil.set(hash, until);
      else clearUntil.set(hash, until);
    }
    if (!hits.size) return false;
    res.setHeader('Cache-Control', 'no-store');
    res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
    return true;
  } catch (err) {
    markMissing(err);
    return false;
  }
}

async function upsertSeen(key: DeviceKey, account: SeenAccount) {
  const memo = `${key.hash}:${account.kind}:${account.id}`;
  const now = Date.now();
  if ((seenUntil.get(memo) || 0) > now) return;
  if (seenUntil.size > 5000) seenUntil.clear();
  seenUntil.set(memo, now + SEEN_MS);
  try {
    await prisma.$executeRawUnsafe(
      `INSERT INTO seen_devices (id, "keyHash", kind, platform, "accountKind", "accountId", "lastSeenAt")
       VALUES ($1, $2, $3, $4, $5, $6, NOW())
       ON CONFLICT ("keyHash", "accountKind", "accountId")
       DO UPDATE SET "lastSeenAt" = NOW(), platform = COALESCE(EXCLUDED.platform, seen_devices.platform)
       WHERE seen_devices."lastSeenAt" < NOW() - INTERVAL '1 hour'`,
      crypto.randomUUID(),
      key.hash,
      key.kind,
      key.platform,
      account.kind,
      account.id
    );
  } catch (err) {
    seenUntil.delete(memo);
    markMissing(err);
  }
}

export async function rememberDevice(req: Request) {
  if (tableMissing) return;
  const keys = deviceKeysFromRequest(req);
  if (!keys.length) return;
  const account = await accountFromRequest(req);
  if (!account) return;
  for (const key of keys) await upsertSeen(key, account);
}

export type DeviceFact = {
  kind: KeyKind | string;
  platform: string | null;
  banned: boolean;
  lastSeenAt: Date | null;
};

export async function devicesForAccounts(buyerIds: string[], staffIds: string[], sourceId: string | null) {
  if (tableMissing) return [] as DeviceFact[];
  try {
    const seen = buyerIds.length || staffIds.length
      ? await prisma.$queryRawUnsafe<{ kind: string; platform: string | null; lastSeenAt: Date; banned: boolean }[]>(
          `SELECT s.kind, s.platform, s."lastSeenAt",
                  EXISTS (
                    SELECT 1 FROM device_bans b
                    WHERE b."keyHash" = s."keyHash" AND b."isActive" = true
                  ) AS banned
           FROM seen_devices s
           WHERE ($1::text[] <> '{}' AND s."accountKind" = 'buyer' AND s."accountId" = ANY($1::text[]))
              OR ($2::text[] <> '{}' AND s."accountKind" = 'seller_staff' AND s."accountId" = ANY($2::text[]))
           ORDER BY s."lastSeenAt" DESC
           LIMIT 12`,
          buyerIds,
          staffIds
        )
      : [];
    const extra = sourceId
      ? await prisma.$queryRawUnsafe<{ kind: string; platform: string | null; lastSeenAt: Date; banned: boolean }[]>(
          `SELECT kind, platform, "createdAt" AS "lastSeenAt", "isActive" AS banned
           FROM device_bans
           WHERE "sourceId" = $1 AND "isActive" = true
           ORDER BY "createdAt" DESC
           LIMIT 12`,
          sourceId
        )
      : [];
    const out: DeviceFact[] = [];
    const seenPairs = new Set<string>();
    for (const row of [...seen, ...extra]) {
      const mark = `${row.kind}:${row.platform || ''}:${row.banned ? 1 : 0}`;
      if (seenPairs.has(mark)) continue;
      seenPairs.add(mark);
      out.push({
        kind: row.kind,
        platform: row.platform,
        banned: row.banned === true,
        lastSeenAt: row.lastSeenAt
      });
    }
    return out;
  } catch (err) {
    markMissing(err);
    return [];
  }
}

function pushKey(map: Map<string, DeviceKey>, key: DeviceKey | null) {
  if (!key || !HASH_RE.test(key.hash) || map.has(key.hash)) return;
  map.set(key.hash, key);
}

function installKey(raw: string, platform: string | null): DeviceKey | null {
  const id = cleanId(raw);
  if (!ID_RE.test(id)) return null;
  return { hash: sha256(id), kind: 'install', platform };
}

async function collectAccountKeys(buyerIds: string[], staffIds: string[]) {
  const map = new Map<string, DeviceKey>();
  if (buyerIds.length || staffIds.length) {
    const seen = await prisma.$queryRawUnsafe<{ keyHash: string; kind: string; platform: string | null }[]>(
      `SELECT "keyHash", kind, platform
       FROM seen_devices
       WHERE ($1::text[] <> '{}' AND "accountKind" = 'buyer' AND "accountId" = ANY($1::text[]))
          OR ($2::text[] <> '{}' AND "accountKind" = 'seller_staff' AND "accountId" = ANY($2::text[]))
       ORDER BY "lastSeenAt" DESC
       LIMIT 40`,
      buyerIds,
      staffIds
    );
    for (const row of seen) {
      const kind: KeyKind = row.kind === 'hardware' ? 'hardware' : 'install';
      pushKey(map, { hash: String(row.keyHash || '').toLowerCase(), kind, platform: row.platform });
    }
  }
  if (!staffIds.length) return [...map.values()];
  const [sessions, trusted, forensic, legal] = await Promise.all([
    prisma.$queryRawUnsafe<{ deviceIdHash: string | null }[]>(
      `SELECT "deviceIdHash" FROM seller_security_sessions
       WHERE "sellerStaffId" = ANY($1::text[]) AND "deviceIdHash" IS NOT NULL
       LIMIT 40`,
      staffIds
    ),
    prisma.$queryRawUnsafe<{ deviceIdHash: string | null }[]>(
      `SELECT "deviceIdHash" FROM seller_trusted_devices
       WHERE "sellerStaffId" = ANY($1::text[]) AND "deviceIdHash" IS NOT NULL
       LIMIT 40`,
      staffIds
    ),
    prisma.$queryRawUnsafe<{ deviceId: string | null }[]>(
      `SELECT "deviceId" FROM seller_forensic_events
       WHERE "sellerStaffId" = ANY($1::text[]) AND "operatorId" IS NULL AND "deviceId" IS NOT NULL
       ORDER BY "createdAt" DESC
       LIMIT 40`,
      staffIds
    ),
    prisma.$queryRawUnsafe<{ deviceId: string | null }[]>(
      `SELECT "deviceId" FROM seller_legal_acceptances
       WHERE "sellerStaffId" = ANY($1::text[]) AND "deviceId" IS NOT NULL
       ORDER BY "acceptedAt" DESC
       LIMIT 20`,
      staffIds
    )
  ]);
  for (const row of [...sessions, ...trusted]) {
    const hash = String(row.deviceIdHash || '').trim().toLowerCase();
    pushKey(map, HASH_RE.test(hash) ? { hash, kind: 'install', platform: null } : null);
  }
  for (const row of [...forensic, ...legal]) {
    pushKey(map, installKey(String(row.deviceId || ''), null));
  }
  return [...map.values()];
}

export async function setBanForAccounts(opts: {
  buyerIds: string[];
  staffIds: string[];
  active: boolean;
  reason: string | null;
  sourceKind: string;
  sourceId: string;
}) {
  const keys = await collectAccountKeys(opts.buyerIds, opts.staffIds);
  if (!keys.length) return 0;
  await prisma.$transaction(async (tx) => {
    for (const key of keys) {
      await tx.$executeRawUnsafe(
        `INSERT INTO device_bans
           (id, "keyHash", kind, platform, reason, "isActive", "sourceKind", "sourceId", "createdAt")
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())
         ON CONFLICT ("keyHash") DO UPDATE SET
           "isActive" = EXCLUDED."isActive",
           reason = COALESCE(EXCLUDED.reason, device_bans.reason),
           platform = COALESCE(EXCLUDED.platform, device_bans.platform),
           kind = EXCLUDED.kind,
           "sourceKind" = EXCLUDED."sourceKind",
           "sourceId" = EXCLUDED."sourceId"`,
        crypto.randomUUID(),
        key.hash,
        key.kind,
        key.platform,
        opts.reason,
        opts.active,
        opts.sourceKind.slice(0, 32),
        opts.sourceId.slice(0, 64)
      );
    }
  });
  bannedUntil.clear();
  clearUntil.clear();
  return keys.length;
}
