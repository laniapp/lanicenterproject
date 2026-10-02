import crypto from 'crypto';
import { prisma } from '../db.js';
import { publishLive } from './liveBus.js';
import {
  scanUrl,
  selfCheck,
  type AuditReport,
  type ScanProgress
} from './securityAuditService.js';

export type SecurityJobStatus = 'queued' | 'running' | 'done' | 'error';

export type SecurityJob = {
  id: string;
  sellerId: string;
  staffId: string | null;
  kind: 'url' | 'self';
  target: string;
  status: SecurityJobStatus;
  phases: string[];
  error?: string;
  errorKey?: string;
  scanId?: string;
  parentScanId?: string;
  createdAt: number;
  updatedAt: number;
};

const jobs = new Map<string, SecurityJob>();
const JOB_TTL_MS = 60 * 60 * 1000;

function pruneJobs() {
  const now = Date.now();
  for (const [id, j] of jobs) {
    if (now - j.updatedAt > JOB_TTL_MS) jobs.delete(id);
  }
}

function emit(job: SecurityJob, phase?: string, extra?: Record<string, unknown>) {
  publishLive({
    type: 'security_scan',
    sellerId: job.sellerId,
    payload: {
      jobId: job.id,
      phase: phase || null,
      status: job.status,
      scanId: job.scanId || null,
      kind: job.kind,
      target: job.target,
      error: job.error || null,
      errorKey: job.errorKey || null,
      ...extra
    }
  });
}

async function persistReport(job: SecurityJob, report: AuditReport): Promise<string> {
  // Platform jobs use in-memory sentinel `__platform__`; DB stores null (Seller FK).
  const dbSellerId =
    !job.sellerId || job.sellerId === '__platform__' ? null : job.sellerId;
  const row = await (prisma as any).securityScan.create({
    data: {
      sellerId: dbSellerId,
      type: job.kind,
      target: job.target,
      score: report.score,
      findings: report.findings,
      meta: {
        phases: report.phases,
        jobId: job.id,
        parentScanId: job.parentScanId || null,
        ...report.meta
      },
      createdByStaffId: job.staffId
    }
  });
  try {
    const { maybeNotifySecurityRegression } = await import('./securityAuditSchedule.js');
    await maybeNotifySecurityRegression({
      sellerId: dbSellerId,
      scanId: row.id,
      type: job.kind,
      target: job.target,
      score: report.score,
      findings: report.findings
    });
  } catch {
    /* ignore notify failures */
  }
  return row.id as string;
}

async function runJob(job: SecurityJob) {
  job.status = 'running';
  job.updatedAt = Date.now();
  emit(job, 'init');

  const onPhase: ScanProgress = (phase) => {
    if (!job.phases.includes(phase)) job.phases.push(phase);
    job.updatedAt = Date.now();
    emit(job, phase);
  };

  try {
    let report: AuditReport;
    if (job.kind === 'url') {
      report = await scanUrl(job.target, { onPhase });
    } else {
      report = await selfCheck(undefined, { onPhase, sellerId: job.sellerId });
    }
    const scanId = await persistReport(job, report);
    job.scanId = scanId;
    job.status = 'done';
    job.updatedAt = Date.now();
    emit(job, 'done', { score: report.score });
  } catch (err: any) {
    job.status = 'error';
    job.error = err?.message || 'Scan failed';
    job.errorKey = err?.errorKey || 'err_security_scan_failed';
    job.updatedAt = Date.now();
    emit(job, 'error');
  }
}

export function getSecurityJob(id: string, sellerId: string): SecurityJob | null {
  pruneJobs();
  const job = jobs.get(id);
  if (!job || job.sellerId !== sellerId) return null;
  return job;
}

export function enqueueSecurityJob(opts: {
  sellerId: string;
  staffId?: string | null;
  kind: 'url' | 'self';
  target: string;
  parentScanId?: string;
}): SecurityJob {
  pruneJobs();
  const id = crypto.randomUUID();
  const job: SecurityJob = {
    id,
    sellerId: opts.sellerId,
    staffId: opts.staffId || null,
    kind: opts.kind,
    target: opts.target,
    status: 'queued',
    phases: [],
    parentScanId: opts.parentScanId,
    createdAt: Date.now(),
    updatedAt: Date.now()
  };
  jobs.set(id, job);
  emit(job, 'queued');
  setImmediate(() => {
    void runJob(job);
  });
  return job;
}
