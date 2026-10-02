/**
 * Expiring support desk invite links for support.lanicenter.com/go/:token
 */
import type { Request, Response } from 'express';
import crypto from 'crypto';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';

const ALLOWED_HOURS = new Set([1, 24, 168]); // 1h, 24h, 7d

function hashToken(raw: string): string {
  return crypto.createHash('sha256').update(raw, 'utf8').digest('hex');
}

function supportPublicOrigin(): string {
  const host = String(ENV.SUPPORT_CHAT_PUBLIC_HOST || 'support.lanicenter.com')
    .split(',')[0]
    .trim()
    .replace(/^https?:\/\//, '');
  return `https://${host || 'support.lanicenter.com'}`;
}

function serializeInvite(row: any, rawToken?: string) {
  const expired = new Date(row.expiresAt).getTime() <= Date.now();
  const revoked = Boolean(row.revokedAt);
  const exhausted = row.useCount >= row.maxUses;
  return {
    id: row.id,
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
      ? { url: `${supportPublicOrigin()}/go/${encodeURIComponent(rawToken)}`, token: rawToken }
      : {})
  };
}

/** POST /api/platform/support-desk/invites */
export async function createSupportDeskInvite(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });

    let hours = Number(req.body?.expiresInHours ?? 24);
    if (!ALLOWED_HOURS.has(hours)) hours = 24;
    let maxUses = Number(req.body?.maxUses ?? 5);
    if (req.body?.oneTime === true) maxUses = 1;
    if (!Number.isFinite(maxUses) || maxUses < 1) maxUses = 5;
    if (maxUses > 50) maxUses = 50;
    const label = String(req.body?.label || '').trim().slice(0, 120) || null;

    const rawToken = crypto.randomBytes(24).toString('hex');
    const tokenHash = hashToken(rawToken);
    const expiresAt = new Date(Date.now() + hours * 60 * 60 * 1000);

    const row = await (prisma as any).supportDeskInvite.create({
      data: {
        tokenHash,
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
          action: 'support_desk.invite_create',
          targetType: 'SupportDeskInvite',
          targetId: row.id,
          meta: { hours, maxUses, label },
          ip: String(req.ip || '').slice(0, 64) || null
        }
      });
    } catch {
      /* ignore audit failures */
    }

    res.status(201).json({ invite: serializeInvite(row, rawToken) });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to create invite' });
  }
}

/** GET /api/platform/support-desk/invites */
export async function listSupportDeskInvites(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });

    const rows = await (prisma as any).supportDeskInvite.findMany({
      orderBy: { createdAt: 'desc' },
      take: 80
    });
    res.json({ invites: rows.map((r: any) => serializeInvite(r)) });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to list invites' });
  }
}

/** POST /api/platform/support-desk/invites/:id/revoke */
export async function revokeSupportDeskInvite(req: Request, res: Response) {
  try {
    const actor = (req as any).PlatformOperator;
    if (!actor?.id) return res.status(401).json({ error: 'Unauthorized' });
    const id = String(req.params.id || '').trim();
    if (!id) return res.status(400).json({ error: 'id required' });

    const row = await (prisma as any).supportDeskInvite.findUnique({ where: { id } });
    if (!row) return res.status(404).json({ error: 'Not found' });

    const updated = await (prisma as any).supportDeskInvite.update({
      where: { id },
      data: { revokedAt: row.revokedAt || new Date() }
    });

    try {
      await (prisma as any).platformAuditLog.create({
        data: {
          actorId: actor.id,
          action: 'support_desk.invite_revoke',
          targetType: 'SupportDeskInvite',
          targetId: id,
          meta: {},
          ip: String(req.ip || '').slice(0, 64) || null
        }
      });
    } catch {
      /* ignore */
    }

    res.json({ invite: serializeInvite(updated) });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to revoke invite' });
  }
}

export function hashSupportDeskToken(raw: string): string {
  return hashToken(raw);
}

/** Redeem invite by raw token — returns expiresAt on success, null on failure. */
export async function redeemSupportDeskInvite(
  rawToken: string
): Promise<{ expiresAt: Date } | null> {
  const token = String(rawToken || '').trim();
  if (!/^[a-f0-9]{32,96}$/i.test(token)) return null;
  const tokenHash = hashToken(token);
  const row = await (prisma as any).supportDeskInvite.findUnique({
    where: { tokenHash }
  });
  if (!row) return null;
  if (row.revokedAt) return null;
  const exp = new Date(row.expiresAt).getTime();
  if (!Number.isFinite(exp) || exp <= Date.now()) return null;
  if (row.useCount >= row.maxUses) return null;

  await (prisma as any).supportDeskInvite.update({
    where: { id: row.id },
    data: { useCount: { increment: 1 } }
  });
  return { expiresAt: new Date(row.expiresAt) };
}
