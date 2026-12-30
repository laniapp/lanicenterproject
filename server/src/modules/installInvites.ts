/**
 * Expiring installer SSO links — unlock ops binaries without web login.
 * Redeem: GET /go/:token → httpOnly cookie → /dl/:signed (streams file; no public /releases path).
 */
import type { Request, Response } from 'express';
import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import { mintInstallGrant } from '../services/distributionGuard.js';
import { listHosts } from '../middleware/hostSurface.js';
import {
  readPublishedAppVersion,
  readPublishedAdminAppVersion,
  readPublishedSellerAppVersion,
  readPublishedBuyerDesktopVersion,
  readPublishedAdminDesktopVersion,
  readPublishedSellerDesktopVersion
} from '../utils/publishedAppVersion.js';

export type InstallAudience = 'ADMIN' | 'SUPPLIER' | 'BUYER';
export type InstallArtifact = 'android' | 'windows' | 'macos' | 'linux';

const ALLOWED_HOURS = new Set([1, 24, 168]);
const ALLOWED_ARTIFACTS = new Set<InstallArtifact>(['android', 'windows', 'macos', 'linux']);
const COOKIE = 'lani_install_dl';
const COOKIE_CAP_MS = 2 * 60 * 60 * 1000;
/** Self-update SSO links from logged-in apps — short TTL. */
const SELF_UPDATE_TTL_MS = 20 * 60 * 1000;

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const staffReleasesDir = path.join(__dirname, '../../public/staff/releases');
const sellerReleasesDir = path.join(__dirname, '../../public/seller/releases');
const siteReleasesDir = path.join(__dirname, '../../public/site/releases');

function hashToken(raw: string): string {
  return crypto.createHash('sha256').update(raw, 'utf8').digest('hex');
}

function cookieSecret(): string {
  return (
    String(ENV.SUPPORT_DESK_COOKIE_SECRET || '').trim() ||
    String(ENV.SUPPORT_GATEWAY_SECRET || '').trim() ||
    String(ENV.JWT_SECRET || '').trim() ||
    'lani-install-dev'
  );
}

function publicOriginFor(_audience: InstallAudience): string {
  // Installer SSO always redeems on the unified download host.
  const host =
    listHosts(String(ENV.HOST_DOWNLOAD || 'download.lanicenter.com'))[0] ||
    'download.lanicenter.com';
  return `https://${host}`;
}

function audienceCode(audience: InstallAudience): string {
  if (audience === 'SUPPLIER') return 's';
  if (audience === 'BUYER') return 'b';
  return 'a';
}

function audienceFromCode(code: string): InstallAudience {
  if (code === 's') return 'SUPPLIER';
  if (code === 'b') return 'BUYER';
  return 'ADMIN';
}

function parseArtifact(raw: unknown): InstallArtifact {
  const v = String(raw || 'android').trim().toLowerCase();
  if (ALLOWED_ARTIFACTS.has(v as InstallArtifact)) return v as InstallArtifact;
  return 'android';
}

function signDownloadGate(
  audience: InstallAudience,
  artifact: InstallArtifact,
  expiresAtMs: number
): string {
  const now = Date.now();
  const exp = Math.min(expiresAtMs, now + COOKIE_CAP_MS);
  const ts = now.toString(36);
  const expPart = Math.floor(exp).toString(36);
  const aud = audienceCode(audience);
  const art = artifact.slice(0, 1); // a|w|m|l
  const sig = crypto
    .createHmac('sha256', cookieSecret())
    .update(`install:${aud}:${art}:${ts}:${expPart}`)
    .digest('hex')
    .slice(0, 40);
  return `${aud}.${art}.${ts}.${expPart}.${sig}`;
}

function readCookie(req: Request, name: string): string {
  const fromLib = (req as any).cookies?.[name];
  if (fromLib) return String(fromLib);
  const raw = String(req.headers.cookie || '');
  const match = raw.match(
    new RegExp(`(?:^|;\\s*)${name.replace(/[.*+?^${}()|[\\]\\\\]/g, '\\$&')}=([^;]+)`)
  );
  return match?.[1] ? decodeURIComponent(match[1]) : '';
}

function parseInstallCookie(
  raw: string
): { audience: InstallAudience; artifact: InstallArtifact; exp: number } | null {
  const parts = raw.trim().split('.');
  // New: a.art.ts.exp.sig (5) — legacy: a.ts.exp.sig (4) → android
  if (parts.length === 5) {
    const [aud, art, ts, expPart, sig] = parts;
    if (!aud || !art || !ts || !expPart || !sig) return null;
    const expect = crypto
      .createHmac('sha256', cookieSecret())
      .update(`install:${aud}:${art}:${ts}:${expPart}`)
      .digest('hex')
      .slice(0, 40);
    if (sig !== expect) return null;
    const exp = parseInt(expPart, 36);
    if (!Number.isFinite(exp) || Date.now() >= exp) return null;
    const audience: InstallAudience = audienceFromCode(aud);
    const artifact: InstallArtifact =
      art === 'w' ? 'windows' : art === 'm' ? 'macos' : art === 'l' ? 'linux' : 'android';
    return { audience, artifact, exp };
  }
  if (parts.length === 4) {
    const [aud, ts, expPart, sig] = parts;
    const expect = crypto
      .createHmac('sha256', cookieSecret())
      .update(`install:${aud}:${ts}:${expPart}`)
      .digest('hex')
      .slice(0, 32);
    if (sig !== expect) return null;
    const exp = parseInt(expPart, 36);
    if (!Number.isFinite(exp) || Date.now() >= exp) return null;
    return {
      audience: audienceFromCode(aud),
      artifact: 'android',
      exp
    };
  }
  return null;
}

/** True if request carries a valid install download cookie for the given audience. */
export function hasValidInstallDownloadCookie(
  req: Request,
  audience: InstallAudience,
  artifact?: InstallArtifact
): boolean {
  const parsed = parseInstallCookie(readCookie(req, COOKIE));
  if (!parsed || parsed.audience !== audience) return false;
  if (artifact && parsed.artifact !== artifact) return false;
  return true;
}

function setInstallCookie(
  res: Response,
  audience: InstallAudience,
  artifact: InstallArtifact,
  expiresAt: Date
) {
  const value = signDownloadGate(audience, artifact, expiresAt.getTime());
  const maxAge = Math.max(
    60,
    Math.min(COOKIE_CAP_MS / 1000, Math.floor((expiresAt.getTime() - Date.now()) / 1000))
  );
  res.cookie(COOKIE, value, {
    httpOnly: true,
    secure: process.env.NODE_ENV === 'production',
    sameSite: 'lax',
    maxAge: maxAge * 1000,
    path: '/'
  });
}

/** Opaque signed blob for /dl/:sig — embeds audience+artifact+exp (+ optional invite id). */
export function mintDlSig(
  audience: InstallAudience,
  artifact: InstallArtifact,
  expiresAtMs: number,
  inviteId?: string | null
): string {
  const exp = Math.min(expiresAtMs, Date.now() + COOKIE_CAP_MS);
  const payload = Buffer.from(
    JSON.stringify({
      a: audienceCode(audience),
      t: artifact,
      e: exp,
      n: crypto.randomBytes(16).toString('hex'),
      ...(inviteId ? { i: String(inviteId) } : {})
    }),
    'utf8'
  ).toString('base64url');
  const mac = crypto
    .createHmac('sha256', cookieSecret())
    .update(`dl:${payload}`)
    .digest('base64url');
  return `${payload}.${mac}`;
}

export function verifyDlSig(
  sig: string
): { audience: InstallAudience; artifact: InstallArtifact; inviteId: string | null } | null {
  const raw = String(sig || '').trim();
  const i = raw.lastIndexOf('.');
  if (i < 16) return null;
  const payload = raw.slice(0, i);
  const mac = raw.slice(i + 1);
  const expect = crypto
    .createHmac('sha256', cookieSecret())
    .update(`dl:${payload}`)
    .digest('base64url');
  if (mac !== expect) return null;
  try {
    const data = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
    const exp = Number(data?.e);
    if (!Number.isFinite(exp) || Date.now() >= exp) return null;
    const audience = audienceFromCode(String(data?.a || 'a'));
    const artifact = parseArtifact(data?.t);
    const inviteId = data?.i ? String(data.i) : null;
    return { audience, artifact, inviteId };
  } catch {
    return null;
  }
}

function resolveReleaseFile(
  audience: InstallAudience,
  artifact: InstallArtifact
): { abs: string; downloadName: string; contentType: string } | null {
  const dir =
    audience === 'ADMIN'
      ? staffReleasesDir
      : audience === 'BUYER'
        ? siteReleasesDir
        : sellerReleasesDir;

  if (artifact === 'android') {
    const meta =
      audience === 'ADMIN'
        ? readPublishedAdminAppVersion()
        : audience === 'BUYER'
          ? readPublishedAppVersion()
          : readPublishedSellerAppVersion();
    const fallbackName =
      audience === 'ADMIN'
        ? 'lanicenter-admin.apk'
        : audience === 'BUYER'
          ? 'lanicenter.apk'
          : 'lanicenter-supplier.apk';
    const candidates = [
      meta?.file ? path.join(dir, meta.file) : '',
      path.join(dir, fallbackName)
    ].filter(Boolean);
    for (const abs of candidates) {
      if (fs.existsSync(abs) && fs.statSync(abs).isFile()) {
        return {
          abs,
          downloadName: meta?.downloadName || path.basename(abs) || fallbackName,
          contentType: 'application/vnd.android.package-archive'
        };
      }
    }
    return null;
  }

  const desk =
    audience === 'ADMIN'
      ? readPublishedAdminDesktopVersion()
      : audience === 'BUYER'
        ? readPublishedBuyerDesktopVersion()
        : readPublishedSellerDesktopVersion();
  const map: Record<string, { files: string[]; name: string; type: string }> = {
    windows: {
      files: [
        desk?.windowsFile || '',
        audience === 'ADMIN'
          ? 'lanicenter-admin-windows.exe'
          : audience === 'BUYER'
            ? 'lanicenter-windows.exe'
            : 'lanicenter-supplier-windows.exe'
      ],
      name:
        audience === 'ADMIN'
          ? 'lanicenter-admin-windows-setup.exe'
          : audience === 'BUYER'
            ? 'LaniCenter-Setup.exe'
            : 'LaniCenter-Supplier-Setup.exe',
      type: 'application/octet-stream'
    },
    macos: {
      files: [
        audience === 'ADMIN'
          ? 'lanicenter-admin-macos.dmg'
          : audience === 'BUYER'
            ? 'lanicenter-macos.dmg'
            : 'lanicenter-supplier-macos.dmg'
      ],
      name:
        audience === 'ADMIN'
          ? 'lanicenter-admin-macos.dmg'
          : audience === 'BUYER'
            ? 'lanicenter-macos.dmg'
            : 'lanicenter-supplier-macos.dmg',
      type: 'application/x-apple-diskimage'
    },
    linux: {
      files: [
        desk?.linuxFile || '',
        audience === 'ADMIN'
          ? 'lanicenter-admin-linux.deb'
          : audience === 'BUYER'
            ? 'lanicenter-linux.deb'
            : 'lanicenter-supplier-linux.deb'
      ],
      name:
        audience === 'ADMIN'
          ? 'lanicenter-admin-linux.deb'
          : audience === 'BUYER'
            ? 'lanicenter-linux.deb'
            : 'lanicenter-supplier-linux.deb',
      type: 'application/vnd.debian.binary-package'
    }
  };
  const spec = map[artifact];
  if (!spec) return null;
  for (const f of spec.files) {
    if (!f) continue;
    const abs = path.join(dir, f);
    if (fs.existsSync(abs) && fs.statSync(abs).isFile()) {
      return { abs, downloadName: spec.name, contentType: spec.type };
    }
  }
  return null;
}

/** Stream release file after /dl/:sig verification (or session caller). */
export function streamInstallArtifact(
  res: Response,
  audience: InstallAudience,
  artifact: InstallArtifact
): void {
  if (artifact === 'android' && audience === 'ADMIN') {
    res.status(404).type('text/plain').send('Lani OPS is the desktop app. It is not installed on a phone.');
    return;
  }
  const found = resolveReleaseFile(audience, artifact);
  if (!found) {
    res.status(404).type('text/plain').send('not ready');
    return;
  }
  if (artifact === 'android') {
    const pkg = audience === 'BUYER' ? 'com.lanicenter.app' : 'com.lanicenter.supplier';
    res.setHeader('X-Lani-Install-Grant', mintInstallGrant(pkg));
  }
  res.setHeader('Content-Type', found.contentType);
  res.setHeader(
    'Content-Disposition',
    `attachment; filename="${found.downloadName.replace(/"/g, '')}"`
  );
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  fs.createReadStream(found.abs).pipe(res);
}

function actorIsOwner(actor: any): boolean {
  if (!actor) return false;
  if (actor.isOwner === true) return true;
  const role = String(actor.role || '').toUpperCase();
  return role === 'OWNER' || role === 'PLATFORM_OWNER';
}

function serializeInvite(row: any, rawToken?: string) {
  const audience = (row.audience === 'SUPPLIER' ? 'SUPPLIER' : 'ADMIN') as InstallAudience;
  const artifact = parseArtifact(row.artifact);
  const expired = new Date(row.expiresAt).getTime() <= Date.now();
  const revoked = Boolean(row.revokedAt);
  const exhausted = row.useCount >= row.maxUses;
  return {
    id: row.id,
    audience,
    artifact,
    label: row.label || null,
    expiresAt: row.expiresAt,
    maxUses: row.maxUses,
    useCount: row.useCount,
    revokedAt: row.revokedAt || null,
    createdAt: row.createdAt,
    createdByOperatorId: row.createdByOperatorId || null,
    status: revoked
      ? 'revoked'
      : expired
        ? 'expired'
        : exhausted
          ? 'exhausted'
          : 'active',
    ...(rawToken
      ? {
          url: `${publicOriginFor(audience)}/go/${encodeURIComponent(rawToken)}?app=${
            audience === 'ADMIN' ? 'admin' : 'supplier'
          }`,
          token: rawToken
        }
      : {})
  };
}

/** POST /api/platform/install-invites — OWNER only */
export async function createInstallInvite(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });
    if (!actorIsOwner(actor)) {
      return res.status(403).json({ error: 'Owner only' });
    }

    const audienceRaw = String(req.body?.audience || 'ADMIN').trim().toUpperCase();
    const audience: InstallAudience = audienceRaw === 'SUPPLIER' ? 'SUPPLIER' : 'ADMIN';
    const artifact = parseArtifact(req.body?.artifact);

    let hours = Number(req.body?.expiresInHours ?? 24);
    if (!ALLOWED_HOURS.has(hours)) hours = 24;
    let maxUses = Number(req.body?.maxUses ?? 5);
    if (req.body?.oneTime === true) maxUses = 1;
    if (!Number.isFinite(maxUses) || maxUses < 1) maxUses = 5;
    if (maxUses > 50) maxUses = 50;
    const label = String(req.body?.label || '').trim().slice(0, 120) || null;

    // Long opaque token (64 bytes → 128 hex)
    const rawToken = crypto.randomBytes(64).toString('hex');
    const tokenHash = hashToken(rawToken);
    const expiresAt = new Date(Date.now() + hours * 60 * 60 * 1000);

    const row = await (prisma as any).appInstallInvite.create({
      data: {
        tokenHash,
        audience,
        artifact,
        expiresAt,
        maxUses,
        useCount: 0,
        label,
        createdByOperatorId: actor.id
      }
    });

    try {
      await (prisma as any).platformAuditLog.create({
        data: {
          actorId: actor.id,
          action: 'install.invite_create',
          targetType: 'AppInstallInvite',
          targetId: row.id,
          meta: { hours, maxUses, label, audience, artifact },
          ip: String(req.ip || '').slice(0, 64) || null
        }
      });
    } catch {
      /* ignore */
    }

    res.status(201).json({ invite: serializeInvite(row, rawToken) });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to create install invite' });
  }
}

/** GET /api/platform/install-invites */
export async function listInstallInvites(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });

    const audienceRaw = String(req.query.audience || '').trim().toUpperCase();
    const where =
      audienceRaw === 'ADMIN' || audienceRaw === 'SUPPLIER'
        ? { audience: audienceRaw }
        : {};

    const rows = await (prisma as any).appInstallInvite.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      take: 80
    });
    res.json({ invites: rows.map((r: any) => serializeInvite(r)) });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to list install invites' });
  }
}

/** POST /api/platform/install-invites/:id/revoke */
export async function revokeInstallInvite(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });
    if (!actorIsOwner(actor)) {
      return res.status(403).json({ error: 'Owner only' });
    }
    const id = String(req.params.id || '').trim();
    if (!id) return res.status(400).json({ error: 'Missing id' });

    const row = await (prisma as any).appInstallInvite.update({
      where: { id },
      data: { revokedAt: new Date() }
    });

    try {
      await (prisma as any).platformAuditLog.create({
        data: {
          actorId: actor.id,
          action: 'install.invite_revoke',
          targetType: 'AppInstallInvite',
          targetId: id,
          meta: {},
          ip: String(req.ip || '').slice(0, 64) || null
        }
      });
    } catch {
      /* ignore */
    }

    res.json({ invite: serializeInvite(row) });
  } catch (err: any) {
    if (err?.code === 'P2025') return res.status(404).json({ error: 'Not found' });
    res.status(500).json({ error: err?.message || 'Failed to revoke invite' });
  }
}

function installGateHtml(opts: {
  title: string;
  heading: string;
  body: string;
  primaryHref?: string;
  primaryLabel?: string;
}): string {
  const btn = opts.primaryHref
    ? `<p style="margin:1.5rem 0 0"><a href="${opts.primaryHref}" style="display:inline-block;background:#0f172a;color:#fff;text-decoration:none;padding:.75rem 1.1rem;border-radius:10px;font-weight:600">${opts.primaryLabel || 'Download'}</a></p>`
    : '';
  return `<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>${opts.title}</title></head>
<body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto;line-height:1.5;color:#0f172a">
<h1 style="font-size:1.35rem;margin:0 0 .75rem">${opts.heading}</h1>
<p style="color:#475569;margin:0">${opts.body}</p>${btn}
</body></html>`;
}

/**
 * Consume one invite use at download time (not on /go).
 * Already-consumed invites still allow /dl retries in the same cookie window.
 */
export async function consumeInstallInviteOnDownload(
  inviteId: string | null | undefined
): Promise<'ok' | 'missing' | 'revoked' | 'expired' | 'exhausted'> {
  const id = String(inviteId || '').trim();
  if (!id) return 'ok';
  const row = await (prisma as any).appInstallInvite.findUnique({ where: { id } });
  if (!row) return 'missing';
  if (row.revokedAt) return 'revoked';
  if (new Date(row.expiresAt).getTime() <= Date.now()) return 'expired';
  if (row.useCount >= row.maxUses) return 'ok'; // already counted — allow retry
  const updated = await (prisma as any).appInstallInvite.updateMany({
    where: {
      id,
      revokedAt: null,
      expiresAt: { gt: new Date() },
      useCount: { lt: row.maxUses }
    },
    data: { useCount: { increment: 1 } }
  });
  if (updated.count >= 1) return 'ok';
  const again = await (prisma as any).appInstallInvite.findUnique({ where: { id } });
  if (!again) return 'missing';
  if (again.revokedAt) return 'revoked';
  if (new Date(again.expiresAt).getTime() <= Date.now()) return 'expired';
  if (again.useCount >= again.maxUses) return 'ok';
  return 'exhausted';
}

/**
 * Redeem raw token → cookie + confirm page (download starts on /dl, which consumes the use).
 */
export async function redeemInstallInvite(
  req: Request,
  res: Response,
  rawToken: string,
  expectedAudience: InstallAudience
): Promise<void> {
  const token = String(rawToken || '').trim();
  if (!/^[a-f0-9]{48,256}$/i.test(token)) {
    res.status(404).type('text/plain').send('Not Found');
    return;
  }
  const tokenHash = hashToken(token);
  const row = await (prisma as any).appInstallInvite.findUnique({ where: { tokenHash } });
  if (!row || row.audience !== expectedAudience) {
    res.status(404).type('text/plain').send('Not Found');
    return;
  }
  if (row.revokedAt) {
    res.status(410).type('html').send(
      installGateHtml({
        title: 'Link revoked',
        heading: 'Link revoked',
        body: 'This installer link was revoked. Ask an admin for a new one.'
      })
    );
    return;
  }
  if (new Date(row.expiresAt).getTime() <= Date.now()) {
    res.status(410).type('html').send(
      installGateHtml({
        title: 'Link expired',
        heading: 'Link expired',
        body: 'This installer link has timed out. Ask an admin for a new one.'
      })
    );
    return;
  }
  if (row.useCount >= row.maxUses) {
    res.status(410).type('html').send(
      installGateHtml({
        title: 'Link already used',
        heading: 'Link already used',
        body: 'This installer link has already been used. Ask an admin for a new one.'
      })
    );
    return;
  }

  // Do NOT increment useCount here — chat/email previews would burn one-time links.
  const artifact = parseArtifact(row.artifact);
  const cookieExp = new Date(
    Math.min(Date.now() + COOKIE_CAP_MS, new Date(row.expiresAt).getTime())
  );
  setInstallCookie(res, expectedAudience, artifact, cookieExp);
  const dl = mintDlSig(expectedAudience, artifact, cookieExp.getTime(), row.id);
  const dlHref = `/dl/${encodeURIComponent(dl)}`;
  res
    .status(200)
    .type('html')
    .send(
      installGateHtml({
        title: 'Download ready',
        heading: 'Download ready',
        body: 'Tap the button below to start your installer download. Opening this page alone does not use up the link.',
        primaryHref: dlHref,
        primaryLabel: 'Download installer'
      })
    );
}

/** Mint a session /dl link for authenticated downloads pages. */
export function mintSessionDlRedirect(
  audience: InstallAudience,
  artifact: InstallArtifact
): string {
  const dl = mintDlSig(audience, artifact, Date.now() + COOKIE_CAP_MS);
  return `/dl/${encodeURIComponent(dl)}`;
}

/** Absolute SSO download URL for in-app updaters (sig alone authorizes /dl). */
export function mintSelfUpdateAbsoluteUrl(
  audience: InstallAudience,
  artifact: InstallArtifact = 'android',
  ttlMs: number = SELF_UPDATE_TTL_MS
): { url: string; expiresAt: string; audience: InstallAudience; artifact: InstallArtifact } {
  const exp = Date.now() + Math.min(Math.max(60_000, ttlMs), COOKIE_CAP_MS);
  const dl = mintDlSig(audience, artifact, exp);
  return {
    url: `${publicOriginFor(audience)}/dl/${encodeURIComponent(dl)}`,
    expiresAt: new Date(exp).toISOString(),
    audience,
    artifact
  };
}

function artifactFromRequest(req: Request): InstallArtifact {
  const raw = (req.body as any)?.artifact ?? (req.query as any)?.artifact ?? 'android';
  return parseArtifact(raw);
}

/** POST — authenticated app mints a short-lived /dl SSO link for self-update. */
export function mintSelfUpdateLinkForAudience(audience: InstallAudience) {
  return (req: Request, res: Response) => {
    try {
      const minted = mintSelfUpdateAbsoluteUrl(audience, artifactFromRequest(req));
      return res.json(minted);
    } catch (err: any) {
      return res.status(500).json({ error: err?.message || 'mint failed' });
    }
  };
}

export function installPortalRemovedHtml(kind: 'admin' | 'supplier'): string {
  const title = kind === 'admin' ? 'Lani Admin' : 'Lani Supplier';
  return `<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>${title}</title></head>
<body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto;line-height:1.5;color:#0f172a">
<h1 style="font-size:1.35rem;margin:0 0 .75rem">${title}</h1>
<p style="color:#475569;margin:0 0 1rem">Use a one-time link from a platform admin, then sign in inside the app.</p>
</body></html>`;
}
