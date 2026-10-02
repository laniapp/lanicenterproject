import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { enqueueSecurityJob, getSecurityJob } from '../services/securityAuditJobs.js';
import { buildSecurityScanPdf } from '../services/securityAuditPdf.js';
import {
  diffFindings,
  resolveStorefrontTargetUrl,
  type AuditFinding
} from '../services/securityAuditService.js';

/** In-memory / job-bus scope for marketplace security audits (not a Seller id). */
export const PLATFORM_SECURITY_SCOPE = '__platform__';

/** DB filter for platform-scoped SecurityScan rows (`sellerId` is null after hardening). */
export const PLATFORM_SECURITY_SCAN_WHERE = { sellerId: null as string | null };

function parsePositiveInt(raw: unknown, fallback: number): number {
  const n = Number.parseInt(String(raw ?? ''), 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function operatorId(req: Request): string | null {
  return String((req as any).platformOperator?.id || (req as any).PlatformOperator?.id || '').trim() || null;
}

function asFindings(raw: unknown): AuditFinding[] {
  return Array.isArray(raw) ? (raw as AuditFinding[]) : [];
}

export class PlatformSecurityAuditController {
  static async scanUrl(req: Request, res: Response) {
    try {
      let url = String(req.body?.url || '').trim();
      if (!url) {
        return res.status(400).json({ error: 'URL is required.', errorKey: 'err_security_url_required' });
      }
      if (!/^https?:\/\//i.test(url)) url = `https://${url}`;
      const job = enqueueSecurityJob({
        sellerId: PLATFORM_SECURITY_SCOPE,
        staffId: operatorId(req),
        kind: 'url',
        target: url
      });
      res.status(202).json({ jobId: job.id, status: job.status });
    } catch (err: any) {
      res.status(err?.status || 500).json({
        error: err.message || 'Scan failed',
        errorKey: err?.errorKey || 'err_security_scan_failed'
      });
    }
  }

  static async scanSelf(req: Request, res: Response) {
    try {
      const job = enqueueSecurityJob({
        sellerId: PLATFORM_SECURITY_SCOPE,
        staffId: operatorId(req),
        kind: 'self',
        target: 'lani-center-self'
      });
      res.status(202).json({ jobId: job.id, status: job.status });
    } catch (err: any) {
      res.status(err?.status || 500).json({
        error: err.message || 'Self-check failed',
        errorKey: err?.errorKey || 'err_security_scan_failed'
      });
    }
  }

  static async jobStatus(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const job = getSecurityJob(id, PLATFORM_SECURITY_SCOPE);
      if (!job) {
        return res.status(404).json({ error: 'Job not found.', errorKey: 'err_security_job_not_found' });
      }
      res.json({ job });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async targets(_req: Request, res: Response) {
    try {
      res.json({ storefrontUrl: resolveStorefrontTargetUrl() });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async history(req: Request, res: Response) {
    try {
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 20), 50);
      const where = PLATFORM_SECURITY_SCAN_WHERE;
      const [items, total] = await Promise.all([
        (prisma as any).securityScan.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          select: {
            id: true,
            type: true,
            target: true,
            score: true,
            createdAt: true,
            createdByStaffId: true
          }
        }),
        (prisma as any).securityScan.count({ where })
      ]);
      res.json({ items, total, page, pageSize });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async getOne(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({
        where: { id, ...PLATFORM_SECURITY_SCAN_WHERE }
      });
      if (!row) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      res.json({ scan: row });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async remove(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const result = await (prisma as any).securityScan.deleteMany({
        where: { id, ...PLATFORM_SECURITY_SCAN_WHERE }
      });
      if (!result?.count) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async rescan(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({
        where: { id, ...PLATFORM_SECURITY_SCAN_WHERE },
        select: { id: true, type: true, target: true }
      });
      if (!row) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      const kind = row.type === 'self' ? 'self' : 'url';
      const job = enqueueSecurityJob({
        sellerId: PLATFORM_SECURITY_SCOPE,
        staffId: operatorId(req),
        kind,
        target: row.target,
        parentScanId: row.id
      });
      res.status(202).json({ jobId: job.id, status: job.status, parentScanId: row.id });
    } catch (err: any) {
      res.status(err?.status || 500).json({
        error: err.message || 'Rescan failed',
        errorKey: err?.errorKey || 'err_security_scan_failed'
      });
    }
  }

  static async diff(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const against = String(req.query.against || '').trim();
      const current = await (prisma as any).securityScan.findFirst({
        where: { id, ...PLATFORM_SECURITY_SCAN_WHERE }
      });
      if (!current) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      const previous = against
        ? await (prisma as any).securityScan.findFirst({
            where: { id: against, ...PLATFORM_SECURITY_SCAN_WHERE }
          })
        : await (prisma as any).securityScan.findFirst({
            where: {
              ...PLATFORM_SECURITY_SCAN_WHERE,
              type: current.type,
              target: current.target,
              id: { not: current.id },
              createdAt: { lt: current.createdAt }
            },
            orderBy: { createdAt: 'desc' }
          });
      if (!previous) {
        return res.status(404).json({ error: 'No previous scan to compare.', errorKey: 'err_security_diff_none' });
      }
      const delta = diffFindings(asFindings(current.findings), asFindings(previous.findings));
      res.json({
        currentId: current.id,
        againstId: previous.id,
        scoreDelta: Number(current.score || 0) - Number(previous.score || 0),
        currentScore: current.score,
        previousScore: previous.score,
        ...delta
      });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async pdf(req: Request, res: Response) {
    try {
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({
        where: { id, ...PLATFORM_SECURITY_SCAN_WHERE }
      });
      if (!row) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      const buf = await buildSecurityScanPdf({
        id: row.id,
        type: row.type,
        target: row.target,
        score: row.score,
        findings: asFindings(row.findings),
        createdAt: row.createdAt
      });
      res.setHeader('Content-Type', 'application/pdf');
      res.setHeader('Content-Disposition', `attachment; filename="security-audit-${row.id}.pdf"`);
      res.send(buf);
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message || 'PDF failed', errorKey: err?.errorKey });
    }
  }

  /** Platform-global schedule flags (not seller-scoped). */
  static async getSchedule(_req: Request, res: Response) {
    try {
      const [en, url] = await Promise.all([
        (prisma as any).setting.findUnique({ where: { key: 'platformSecurityAuditScheduleEnabled' } }),
        (prisma as any).setting.findUnique({ where: { key: 'platformSecurityAuditTargetUrl' } })
      ]);
      res.json({
        enabled: String(en?.value || '') === 'true',
        targetUrl: String(url?.value || '').trim(),
        storefrontUrl: resolveStorefrontTargetUrl(),
        cronHint: 'Sun 03:00 Asia/Baghdad'
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async saveSchedule(req: Request, res: Response) {
    try {
      const enabled = String(req.body?.enabled ?? req.body?.securityAuditScheduleEnabled ?? '')
        .toLowerCase() === 'true' || req.body?.enabled === true;
      const targetUrl = String(req.body?.targetUrl ?? req.body?.securityAuditTargetUrl ?? '').trim();
      await prisma.$transaction([
        prisma.setting.upsert({
          where: { key: 'platformSecurityAuditScheduleEnabled' },
          update: { value: enabled ? 'true' : 'false' },
          create: { key: 'platformSecurityAuditScheduleEnabled', value: enabled ? 'true' : 'false' }
        }),
        prisma.setting.upsert({
          where: { key: 'platformSecurityAuditTargetUrl' },
          update: { value: targetUrl },
          create: { key: 'platformSecurityAuditTargetUrl', value: targetUrl }
        })
      ]);
      res.json({ status: 'ok', enabled, targetUrl });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
