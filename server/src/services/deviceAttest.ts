/**
 * Snapchat-style ban bits.
 * iPhone: Apple DeviceCheck bit 0, stored by Apple on the device.
 * Android: Play Integrity device-recall bit, stored by Google on the device.
 * The website has no hardware id. A banned account is refused at sign-in.
 * Tokens are not logged. IMEI is not collected.
 */
import crypto from 'crypto';
import fs from 'fs';
import type { Request, Response } from 'express';
import { loadFcmServiceAccounts } from './fcmSend.js';
import {
  accountFromRequest,
  accountIsBanned,
  activatePresentedKeys,
  hardwareLifted,
  rememberDevice,
} from './deviceBan.js';

const APPLE_TEAM = process.env.APPLE_DEVICECHECK_TEAM_ID || 'J788G4YFDV';
const APPLE_KEY_ID = process.env.APPLE_DEVICECHECK_KEY_ID || '';
const APPLE_KEY_PATH = process.env.APPLE_DEVICECHECK_KEY_PATH || '';
const APPLE_HOST = process.env.APPLE_DEVICECHECK_HOST || 'https://api.devicecheck.apple.com';

const PACKAGES: Record<string, string> = {
  'lanicenter-flutter': 'com.lanicenter.app',
  'lanicenter-supplier-flutter': 'com.lanicenter.supplier',
};

type ServiceAccount = { project_id?: string; client_email?: string; private_key?: string };

const playTokens = new Map<string, { token: string; exp: number }>();

function appleKeyPem() {
  if (!APPLE_KEY_ID || !APPLE_KEY_PATH) return null;
  try {
    return fs.readFileSync(APPLE_KEY_PATH, 'utf8');
  } catch {
    return null;
  }
}

function appleJwt(pem: string) {
  const header = Buffer.from(JSON.stringify({ alg: 'ES256', kid: APPLE_KEY_ID, typ: 'JWT' })).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const body = Buffer.from(JSON.stringify({ iss: APPLE_TEAM, iat: now })).toString('base64url');
  const unsigned = `${header}.${body}`;
  const sign = crypto.createSign('SHA256');
  sign.update(unsigned);
  sign.end();
  const signature = sign.sign({ key: pem, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  return `${unsigned}.${signature}`;
}

async function appleBits(token: string, bit0: boolean | null) {
  const pem = appleKeyPem();
  if (!pem) return null;
  const payload: Record<string, unknown> = {
    device_token: token,
    transaction_id: crypto.randomUUID(),
    timestamp: Date.now(),
  };
  const path = bit0 === null ? 'query_two_bits' : 'update_two_bits';
  if (bit0 !== null) {
    payload.bit0 = bit0;
    payload.bit1 = false;
  }
  try {
    const res = await fetch(`${APPLE_HOST}/v1/${path}`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${appleJwt(pem)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(payload),
    });
    if (!res.ok) return null;
    if (bit0 !== null) return { bit0 };
    const json = (await res.json().catch(() => null)) as { bit0?: boolean } | null;
    return { bit0: json?.bit0 === true };
  } catch {
    return null;
  }
}

async function playAccess(sa: ServiceAccount) {
  const projectId = String(sa.project_id || '');
  const now = Math.floor(Date.now() / 1000);
  const cached = playTokens.get(projectId);
  if (cached && cached.exp > now + 60) return cached.token;
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT' })).toString('base64url');
  const claim = Buffer.from(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/playintegrity',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  })).toString('base64url');
  const unsigned = `${header}.${claim}`;
  const key = String(sa.private_key || '').replace(/\\n/g, '\n');
  const sign = crypto.createSign('RSA-SHA256');
  sign.update(unsigned);
  sign.end();
  const assertion = `${unsigned}.${sign.sign(key).toString('base64url')}`;
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const json = (await res.json().catch(() => null)) as { access_token?: string; expires_in?: number } | null;
  if (!res.ok || !json?.access_token) return null;
  playTokens.set(projectId, { token: json.access_token, exp: now + Number(json.expires_in || 3600) });
  return json.access_token;
}

function packageName(req: Request) {
  const client = String(req.headers['x-client'] || '');
  return PACKAGES[client] || 'com.lanicenter.app';
}

async function playJson(sa: ServiceAccount, url: string, body: Record<string, unknown>) {
  const access = await playAccess(sa);
  if (!access) return null;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${access}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) return null;
  return (await res.json().catch(() => null)) as Record<string, unknown> | null;
}

function bitFirstOf(payload: Record<string, unknown> | null) {
  const external = payload?.tokenPayloadExternal as Record<string, unknown> | undefined;
  const recall = external?.deviceRecall as Record<string, unknown> | undefined;
  const values = recall?.values as Record<string, unknown> | undefined;
  const details = external?.requestDetails as Record<string, unknown> | undefined;
  return {
    bitFirst: values?.bitFirst === true,
    nonce: String(details?.nonce || ''),
    packageName: String(details?.requestPackageName || ''),
  };
}

export type PlayIntegrityReport = {
  packageName: string;
  verdict: string;
  licensing: string;
  certs: string[];
  device: string[];
  nonce: string;
  timestampMs: number;
};

function recordOf(value: unknown): Record<string, unknown> | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  return value as Record<string, unknown>;
}

function stringList(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value.filter((item): item is string => typeof item === 'string' && item.length > 0);
}

function certHex(value: string): string {
  const trimmed = value.trim();
  if (/^[0-9a-fA-F]{64}$/.test(trimmed)) return trimmed.toLowerCase();
  try {
    const normalized = trimmed.replace(/-/g, '+').replace(/_/g, '/');
    const buf = Buffer.from(normalized, 'base64');
    if (buf.length === 32) return buf.toString('hex');
  } catch {
    return '';
  }
  return '';
}

/** Google-signed verdict for one Android package. Null when the token does not match. */
export async function inspectPlayIntegrity(
  integrityToken: string,
  nonce: string,
  expectedPackage: string,
): Promise<PlayIntegrityReport | null> {
  for (const sa of loadFcmServiceAccounts()) {
    const json = await playJson(
      sa,
      `https://playintegrity.googleapis.com/v1/${expectedPackage}:decodeIntegrityToken`,
      { integrity_token: integrityToken },
    );
    const external = recordOf(json?.tokenPayloadExternal);
    if (!external) continue;
    const details = recordOf(external.requestDetails);
    const app = recordOf(external.appIntegrity);
    const device = recordOf(external.deviceIntegrity);
    const account = recordOf(external.accountDetails);
    const gotNonce = String(details?.nonce || '');
    const pkg = String(details?.requestPackageName || app?.packageName || '');
    if (!gotNonce || gotNonce !== nonce || pkg !== expectedPackage) continue;
    const certs = stringList(app?.certificateSha256Digest)
      .map(certHex)
      .filter((item) => item.length === 64);
    return {
      packageName: pkg,
      verdict: String(app?.appRecognitionVerdict || ''),
      licensing: String(account?.appLicensingVerdict || ''),
      certs,
      device: stringList(device?.deviceRecognitionVerdict),
      nonce: gotNonce,
      timestampMs: Number(details?.timestampMillis || 0),
    };
  }
  return null;
}

async function readIntegrity(req: Request, integrityToken: string, nonce: string) {
  const name = packageName(req);
  for (const sa of loadFcmServiceAccounts()) {
    const json = await playJson(
      sa,
      `https://playintegrity.googleapis.com/v1/${name}:decodeIntegrityToken`,
      { integrity_token: integrityToken }
    );
    const parsed = bitFirstOf(json);
    if (!parsed.nonce) continue;
    if (parsed.nonce !== nonce || (parsed.packageName && parsed.packageName !== name)) return null;
    return parsed;
  }
  return null;
}

async function writeRecall(req: Request, integrityToken: string, bitFirst: boolean) {
  const name = packageName(req);
  for (const sa of loadFcmServiceAccounts()) {
    const json = await playJson(
      sa,
      `https://playintegrity.googleapis.com/v1/${name}/deviceRecall:write`,
      { integrityToken, newValues: { bitFirst } }
    );
    if (json) return;
  }
}

function cleanToken(raw: unknown, max: number) {
  const value = String(raw || '').trim();
  if (value.length < 16 || value.length > max) return '';
  // Play Integrity tokens are JWTs, so '.' must be allowed.
  if (!/^[A-Za-z0-9+/=_.-]+$/.test(value)) return '';
  return value;
}

export async function attestDevice(req: Request, res: Response) {
  try {
    await rememberDevice(req);
    const account = await accountFromRequest(req);
    let banned = account ? await accountIsBanned(account.kind, account.id) : false;
    const lifted = !banned && (await hardwareLifted(req));
    const deviceCheck = cleanToken(req.body?.deviceCheckToken, 8000);
    const integrity = cleanToken(req.body?.integrityToken, 20000);
    const nonce = cleanToken(req.body?.nonce, 200);

    if (deviceCheck) {
      if (banned) await appleBits(deviceCheck, true);
      else if (lifted) await appleBits(deviceCheck, false);
      else {
        const bits = await appleBits(deviceCheck, null);
        if (bits?.bit0) banned = true;
      }
    }

    if (integrity && nonce) {
      const verdict = await readIntegrity(req, integrity, nonce);
      if (verdict?.bitFirst) banned = true;
      if (verdict && banned && !verdict.bitFirst) await writeRecall(req, integrity, true);
      if (verdict && lifted) await writeRecall(req, integrity, false);
    }

    if (banned) {
      await activatePresentedKeys(req, account?.kind || 'device', account?.id || 'device');
      res.setHeader('Cache-Control', 'no-store');
      return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
    }
    return res.json({ status: 'ok', banned: false });
  } catch {
    return res.json({ status: 'ok', banned: false });
  }
}
