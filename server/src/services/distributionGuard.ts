/**
 * Phone apps may connect only when Google Play recognizes the install,
 * or when the running app is signed with the official upload certificate
 * (the binary served by the SSO installer link /dl/:sig).
 * Any other signature is a different build and is refused.
 *
 * LANI_DISTRIBUTION_GUARD:
 *   strict (default) — every Android buyer and supplier request needs a ticket
 *   enforce — only clients that send X-Platform: android
 *   off — pause the check
 */
import crypto from 'crypto';
import type { Request, Response } from 'express';
import { ENV } from '../config/env.js';
import { inspectPlayIntegrity, type PlayIntegrityReport } from './deviceAttest.js';

const PHONE_CLIENTS: Record<string, string> = {
  'lanicenter-flutter': 'com.lanicenter.app',
  'lanicenter-supplier-flutter': 'com.lanicenter.supplier',
};

/** Upload key that signs the SSO installer. Not the Play app-signing key. */
const UPLOAD_CERT = 'd2031dc084ef69a21aa2798ec625f0306d46d4f98774e9f7b1baed675cd8fd23';

const TICKET_SECONDS = 6 * 60 * 60;

type PhoneClient = { client: string; pkg: string };
type GuardMode = 'off' | 'enforce' | 'strict';

function guardMode(): GuardMode {
  const raw = String(process.env.LANI_DISTRIBUTION_GUARD || 'strict').trim().toLowerCase();
  if (raw === 'off' || raw === '0' || raw === 'false') return 'off';
  if (raw === 'enforce') return 'enforce';
  return 'strict';
}

function uploadCerts(): Set<string> {
  const extra = String(process.env.LANI_UPLOAD_CERT_SHA256 || '')
    .split(',')
    .map((item) => item.trim().toLowerCase())
    .filter((item) => /^[0-9a-f]{64}$/.test(item));
  return new Set([UPLOAD_CERT, ...extra]);
}

export function officialAndroidBuild(report: PlayIntegrityReport): boolean {
  const skew = Math.abs(Date.now() - report.timestampMs);
  if (!report.timestampMs || skew > 15 * 60 * 1000) return false;
  const deviceOk = report.device.some(
    (item) =>
      item === 'MEETS_BASIC_INTEGRITY' ||
      item === 'MEETS_DEVICE_INTEGRITY' ||
      item === 'MEETS_STRONG_INTEGRITY',
  );
  if (!deviceOk) return false;
  if (report.verdict === 'PLAY_RECOGNIZED') return true;
  if (report.verdict !== 'UNRECOGNIZED_VERSION') return false;
  const allowed = uploadCerts();
  return report.certs.some((cert) => allowed.has(cert));
}

function androidPhone(req: Request): PhoneClient | null {
  const client = String(req.headers['x-client'] || '').trim();
  const pkg = PHONE_CLIENTS[client];
  if (!pkg) return null;
  const platform = String(req.headers['x-platform'] || '').toLowerCase();
  const ua = String(req.headers['user-agent'] || '');
  if (platform === 'ios' || /iPhone|iPad/.test(ua)) return null;
  if (platform === 'android' || /Android/i.test(ua)) return { client, pkg };
  return null;
}

function phoneToCheck(req: Request): PhoneClient | null {
  const phone = androidPhone(req);
  if (!phone) return null;
  const mode = guardMode();
  if (mode === 'off') return null;
  if (mode === 'enforce' && String(req.headers['x-platform'] || '').toLowerCase() !== 'android') {
    return null;
  }
  return phone;
}

function ticketMac(client: string, pkg: string, exp: number): string {
  return crypto
    .createHmac('sha256', ENV.JWT_SECRET)
    .update(`${client}|${pkg}|${exp}`)
    .digest('base64url');
}

function validTicket(req: Request, phone: PhoneClient): boolean {
  const raw = String(req.headers['x-distribution'] || '');
  const parts = raw.split('.');
  if (parts.length !== 3 || parts[0] !== 'v1') return false;
  const exp = Number(parts[1]);
  if (!Number.isFinite(exp) || exp < Math.floor(Date.now() / 1000)) return false;
  const mac = ticketMac(phone.client, phone.pkg, exp);
  const given = Buffer.from(parts[2]);
  const expected = Buffer.from(mac);
  if (given.length !== expected.length) return false;
  return crypto.timingSafeEqual(given, expected);
}

function blocked(res: Response) {
  res.setHeader('Cache-Control', 'no-store');
  res.status(403).json({
    error: 'This app build cannot connect.',
    errorKey: 'distribution_blocked',
  });
}

function cleanToken(raw: unknown, max: number): string {
  const value = String(raw || '').trim();
  if (value.length < 16 || value.length > max) return '';
  if (!/^[A-Za-z0-9+/=_-]+$/.test(value)) return '';
  return value;
}

export async function issueDistribution(req: Request, res: Response) {
  const phone = androidPhone(req);
  if (!phone) {
    return res.status(400).json({
      error: 'Android app required.',
      errorKey: 'distribution_blocked',
    });
  }
  const integrity = cleanToken(req.body?.integrityToken, 20000);
  const nonce = cleanToken(req.body?.nonce, 200);
  if (!integrity || !nonce) return blocked(res);
  const report = await inspectPlayIntegrity(integrity, nonce, phone.pkg);
  if (!report || !officialAndroidBuild(report)) return blocked(res);
  const exp = Math.floor(Date.now() / 1000) + TICKET_SECONDS;
  const ticket = `v1.${exp}.${ticketMac(phone.client, phone.pkg, exp)}`;
  res.setHeader('Cache-Control', 'no-store');
  return res.json({ ticket, expiresAt: exp });
}

export async function rejectUnofficialBuild(req: Request, res: Response): Promise<boolean> {
  const phone = phoneToCheck(req);
  if (!phone) return false;
  const path = req.path || '';
  if (path === '/api/device/distribution' || path === '/api/device/attest') return false;
  if (validTicket(req, phone)) return false;
  blocked(res);
  return true;
}
