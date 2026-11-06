import crypto from 'crypto';
import type { Request, Response } from 'express';
import bcrypt from 'bcryptjs';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import { clientIp } from '../utils/ipLookup.js';
import { consumePhoneOtpCode, normalizeIraqPhone, debugCodeField } from '../services/otpService.js';
import { startPhoneVerification } from '../services/phoneVerifyOrchestrator.js';
import {
  getMagnetContent,
  LEAD_MAGNET_SET,
  resolveMagnetLocale,
} from '../services/leadMagnetContent.js';
import { issueBuyerTokens } from './storefrontTokens.js';

type BuyerAwareRequest = Request & {
  buyer?: { id: string; email?: string | null; phone?: string | null; name: string };
};

function cleanStr(v: unknown, max = 64): string | null {
  if (v == null) return null;
  const s = String(v).trim();
  if (!s) return null;
  return s.slice(0, max);
}

function phoneHash(phone: string): string {
  return crypto
    .createHash('sha256')
    .update(`${ENV.JWT_SECRET}:lead:${phone}`)
    .digest('hex');
}

function randomPassword(): string {
  return crypto.randomBytes(18).toString('base64url');
}

export class LeadMagnetController {
  /** GET /api/storefront/lead-magnets/:slug */
  static async get(req: Request, res: Response) {
    const slug = String(req.params.slug || '').trim().toLowerCase();
    if (!LEAD_MAGNET_SET.has(slug)) {
      return res.status(404).json({ error: 'Unknown magnet', errorKey: 'err_magnet_unknown' });
    }
    const locale = resolveMagnetLocale(
      String(req.query.lang || req.headers['accept-language'] || '')
    );
    const copy = getMagnetContent(slug, locale)!;
    return res.json({
      slug,
      locale,
      keyword: copy.keyword,
      title: copy.title,
      subtitle: copy.subtitle,
      tip1: copy.tip1,
      tipsLockedCount: copy.tipsLocked.length,
      ctaUnlock: copy.ctaUnlock,
      nextDefault: copy.nextDefault,
      appDeepLink: copy.appDeepLink,
    });
  }

  /**
   * POST /api/storefront/lead-magnets/:slug/capture
   * Logs phone_hash + starts login or register OTP.
   */
  static async capture(req: Request, res: Response) {
    try {
      const slug = String(req.params.slug || '').trim().toLowerCase();
      if (!LEAD_MAGNET_SET.has(slug)) {
        return res.status(404).json({ error: 'Unknown magnet', errorKey: 'err_magnet_unknown' });
      }
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      if (!phone || phone.length < 12) {
        return res.status(400).json({ error: 'Valid phone is required.', errorKey: 'required' });
      }
      const locale = resolveMagnetLocale(
        String(req.body?.locale || req.query.lang || req.headers['accept-language'] || '')
      );
      const source = cleanStr(req.body?.source || req.body?.utm_source);
      const creatorCode = cleanStr(req.body?.creator_code || req.body?.creator || req.body?.ref);

      const hash = phoneHash(phone);
      await prisma.leadMagnetCapture.create({
        data: {
          slug,
          phoneHash: hash,
          source,
          creatorCode,
          locale,
          mode: 'open',
        },
      });

      const buyer = await prisma.buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] },
      });

      if (buyer && buyer.isActive) {
        const started = await startPhoneVerification({
          phoneRaw: phone,
          channel: req.body?.provider || req.body?.channel || 'whatsapp',
          language: req.body?.language || locale,
          requesterIp: clientIp(req),
          deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
          app: 'buyer',
          purpose: 'login',
        });
        return res.json({
          status: 'ok',
          mode: 'login',
          delivered: started.delivered,
          provider: started.provider,
          mock: started.mock,
          phone: started.phone,
          ...debugCodeField(started.debugCode),
        });
      }

      if (buyer && !buyer.isActive) {
        return res.status(403).json({ error: 'Account inactive.', errorKey: 'err_account_inactive' });
      }

      const started = await startPhoneVerification({
        phoneRaw: phone,
        channel: req.body?.provider || req.body?.channel || 'whatsapp',
        language: req.body?.language || locale,
        requesterIp: clientIp(req),
        deviceId: String(req.headers['x-device-id'] || req.body?.deviceId || '').trim() || null,
        app: 'buyer',
        purpose: 'register',
      });
      return res.json({
        status: 'ok',
        mode: 'register',
        delivered: started.delivered,
        provider: started.provider,
        mock: started.mock,
        phone: started.phone,
        ...debugCodeField(started.debugCode),
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      return res.status(status).json({
        error: err.message || 'Capture failed',
        errorKey: err.errorKey || 'err_generic',
      });
    }
  }

  /**
   * POST /api/storefront/lead-magnets/:slug/unlock
   * Verify OTP → session (login or auto-register) → return locked tips.
   */
  static async unlock(req: BuyerAwareRequest, res: Response) {
    try {
      const slug = String(req.params.slug || '').trim().toLowerCase();
      if (!LEAD_MAGNET_SET.has(slug)) {
        return res.status(404).json({ error: 'Unknown magnet', errorKey: 'err_magnet_unknown' });
      }
      const phoneRaw = String(req.body?.phone || req.body?.phoneNumber || '').trim();
      const phone = normalizeIraqPhone(phoneRaw);
      const code = String(req.body?.code || req.body?.otp || '').trim();
      const mode = String(req.body?.mode || 'login').trim().toLowerCase();
      const name = String(req.body?.name || '').trim() || 'Lani buyer';
      const locale = resolveMagnetLocale(
        String(req.body?.locale || req.query.lang || req.headers['accept-language'] || '')
      );

      if (!phone) {
        return res.status(400).json({ error: 'Phone required', errorKey: 'required' });
      }
      if (!code) {
        return res.status(400).json({ error: 'Code required', errorKey: 'err_otp_required' });
      }

      const ok = await consumePhoneOtpCode(phone, code);
      if (!ok) {
        return res.status(400).json({ error: 'Invalid or expired code.', errorKey: 'err_otp_invalid' });
      }

      let buyer = await prisma.buyer.findFirst({
        where: { OR: [{ phone }, { phone: phoneRaw }] },
      });

      if (!buyer && mode === 'register') {
        buyer = await prisma.buyer.create({
          data: {
            name: name.slice(0, 80),
            phone,
            passwordHash: await bcrypt.hash(randomPassword(), 12),
          },
        });
      }

      if (!buyer || !buyer.isActive) {
        return res.status(404).json({
          error: 'No account found for this phone.',
          errorKey: 'err_phone_not_registered',
        });
      }

      const tokens = await issueBuyerTokens(buyer);
      if ('deviceBanned' in tokens) {
        return res.status(403).json({ error: 'This device is blocked.', errorKey: 'err_device_banned' });
      }

      const hash = phoneHash(phone);
      await prisma.leadMagnetCapture.create({
        data: {
          slug,
          phoneHash: hash,
          buyerId: buyer.id,
          source: cleanStr(req.body?.source),
          creatorCode: cleanStr(req.body?.creator_code || req.body?.creator),
          locale,
          mode: mode === 'register' ? 'register' : 'login',
          deliveredAt: new Date(),
        },
      });

      const copy = getMagnetContent(slug, locale)!;
      return res.json({
        status: 'ok',
        ...tokens,
        magnet: {
          slug,
          locale,
          tip1: copy.tip1,
          tipsLocked: copy.tipsLocked,
          nextDefault: copy.nextDefault,
          appDeepLink: copy.appDeepLink,
        },
      });
    } catch (err: any) {
      const status = Number(err?.status) || 500;
      return res.status(status).json({
        error: err.message || 'Unlock failed',
        errorKey: err.errorKey || 'err_generic',
      });
    }
  }

  /** GET /api/platform/lead-magnets/summary?days=7 */
  static async summary(req: Request, res: Response) {
    try {
      const days = Math.min(90, Math.max(1, Number(req.query.days) || 7));
      const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
      const grouped = await prisma.leadMagnetCapture.groupBy({
        by: ['slug'],
        where: { createdAt: { gte: since } },
        _count: { _all: true },
      });
      const delivered = await prisma.leadMagnetCapture.count({
        where: { createdAt: { gte: since }, deliveredAt: { not: null } },
      });
      return res.json({
        days,
        since: since.toISOString(),
        bySlug: Object.fromEntries(grouped.map((g) => [g.slug, g._count._all])),
        delivered,
      });
    } catch (err) {
      console.warn('[lead-magnet] summary failed', (err as Error)?.message || err);
      return res.status(500).json({ error: 'Summary failed', errorKey: 'err_magnet_summary' });
    }
  }
}
