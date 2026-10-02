import { Request, Response } from 'express';
import { prisma } from '../db.js';
import { requireTenantSellerId } from '../middleware/sellerTenant.js';
import { enqueueSecurityJob, getSecurityJob } from '../services/securityAuditJobs.js';
import { buildSecurityScanPdf } from '../services/securityAuditPdf.js';
import {
  diffFindings,
  resolveStorefrontTargetUrl,
  type AuditFinding
} from '../services/securityAuditService.js';

function parsePositiveInt(raw: unknown, fallback: number): number {
  const n = Number.parseInt(String(raw ?? ''), 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function staffId(req: Request): string | null {
  return String((req as any).user?.id || '').trim() || null;
}

function asFindings(raw: unknown): AuditFinding[] {
  return Array.isArray(raw) ? (raw as AuditFinding[]) : [];
}

export class SecurityAuditController {
  static async scanUrl(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      let url = String(req.body?.url || '').trim();
      if (!url) {
        return res.status(400).json({ error: 'URL is required.', errorKey: 'err_security_url_required' });
      }
      if (!/^https?:\/\//i.test(url)) url = `https://${url}`;
      const job = enqueueSecurityJob({
        sellerId,
        staffId: staffId(req),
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
      const sellerId = requireTenantSellerId(req);
      const job = enqueueSecurityJob({
        sellerId,
        staffId: staffId(req),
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const job = getSecurityJob(id, sellerId);
      if (!job) {
        return res.status(404).json({ error: 'Job not found.', errorKey: 'err_security_job_not_found' });
      }
      res.json({ job });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async targets(req: Request, res: Response) {
    try {
      requireTenantSellerId(req);
      const storefrontUrl = resolveStorefrontTargetUrl();
      res.json({ storefrontUrl });
    } catch (err: any) {
      res.status(err?.status || 500).json({ error: err.message, errorKey: err?.errorKey });
    }
  }

  static async history(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 20), 50);
      const where = { sellerId };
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({
        where: { id, sellerId }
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const result = await (prisma as any).securityScan.deleteMany({
        where: { id, sellerId }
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({
        where: { id, sellerId },
        select: { id: true, type: true, target: true }
      });
      if (!row) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      const kind = row.type === 'self' ? 'self' : 'url';
      const job = enqueueSecurityJob({
        sellerId,
        staffId: staffId(req),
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const against = String(req.query.against || '').trim();
      const current = await (prisma as any).securityScan.findFirst({ where: { id, sellerId } });
      if (!current) {
        return res.status(404).json({ error: 'Scan not found.', errorKey: 'err_security_scan_not_found' });
      }
      let previous = against
        ? await (prisma as any).securityScan.findFirst({ where: { id: against, sellerId } })
        : await (prisma as any).securityScan.findFirst({
            where: {
              sellerId,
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
      const sellerId = requireTenantSellerId(req);
      const id = String(req.params.id || '').trim();
      const row = await (prisma as any).securityScan.findFirst({ where: { id, sellerId } });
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
}
