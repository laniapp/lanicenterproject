import type { Request, Response } from 'express';
import { Prisma } from '@prisma/client';
import { prisma } from '../db.js';
import {
  persistKycImage,
  parseDataUrlOrBuffer,
  kycAbsPath,
  verifyKycSignature
} from '../utils/kycStore.js';
import { isBrowserDocumentNav } from '../middleware/hostSurface.js';
import { deviceFromRequest, writeSellerForensic } from '../services/sellerForensic.js';
import {
  defaultRejectLabel,
  parseKycFixIssues,
  serializeFixIssues,
  type KycFixIssue
} from './kycFixIssues.js';
import fs from 'fs';
import { recordKycUploadFail } from '../services/opsEventService.js';

export const CURRENT_TERMS_VERSION = 'v1.0-2026';

const DOC_KINDS = new Set([
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID',
  'COMPANY_INCORPORATION',
  'COMMERCIAL_LICENSE'
]);

const REQUIRED_ALL = [
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID'
] as const;

const REQUIRED_COMPANY = ['COMPANY_INCORPORATION', 'COMMERCIAL_LICENSE'] as const;

function originOf(req: Request): string {
  const proto = String(req.headers['x-forwarded-proto'] || req.protocol || 'https')
    .split(',')[0]
    .trim();
  const host = String(req.headers['x-forwarded-host'] || req.headers.host || '')
    .split(',')[0]
    .trim();
  return host ? `${proto}://${host}` : '';
}

function staffSellerId(req: Request): string | null {
  return String((req as any).user?.sellerId || '').trim() || null;
}

function staffId(req: Request): string | null {
  return String((req as any).user?.id || '').trim() || null;
}

function platformActor(req: Request): any {
  return (req as any).PlatformOperator || (req as any).user || {};
}

function operatorCanReview(req: Request): boolean {
  const u = platformActor(req);
  if (String(u.role || '').toUpperCase() === 'OWNER') return true;
  const perms = Array.isArray(u.permissions) ? u.permissions.map(String) : [];
  return perms.includes('kyc.review');
}

function serializeProfile(row: any) {
  if (!row) return null;
  return {
    ...row,
    fixIssues: serializeFixIssues(row.fixIssues),
    storeLat: row.storeLat != null ? Number(row.storeLat) : null,
    storeLng: row.storeLng != null ? Number(row.storeLng) : null,
    dateOfBirth:
      row.dateOfBirth instanceof Date
        ? row.dateOfBirth.toISOString().slice(0, 10)
        : row.dateOfBirth
  };
}

function latestDocsByKind(docs: any[]) {
  const map = new Map<string, any>();
  for (const d of docs) {
    if (!map.has(d.kind)) map.set(d.kind, d);
  }
  return map;
}

export class KycController {
  /** GET /api/seller/kyc — status + profile + latest docs (no signed media for staff). */
  static async getMine(req: Request, res: Response) {
    try {
      const sellerId = staffSellerId(req);
      if (!sellerId) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });

      // Migrate interim settings idCardFront/Back → private KYC docs (idempotent).
      try {
        const { migrateIdCardSettingsToKyc } = await import('../services/kycMigrateSettings.js');
        await migrateIdCardSettingsToKyc(sellerId);
      } catch {
        /* non-fatal */
      }

      const [seller, profile, docs, latestTerms] = await Promise.all([
        prisma.seller.findUnique({
          where: { id: sellerId },
          select: {
            id: true,
            name: true,
            verificationStatus: true,
            rejectionReason: true,
            verifiedAt: true,
            suspendedAt: true,
            archivedAt: true,
            isActive: true
          }
        }),
        prisma.sellerKycProfile.findUnique({ where: { sellerId } }),
        prisma.sellerKycDocument.findMany({
          where: { sellerId, status: { not: 'SUPERSEDED' } },
          orderBy: { createdAt: 'desc' },
          take: 40
        }),
        prisma.sellerLegalAcceptance.findFirst({
          where: { sellerId },
          orderBy: { acceptedAt: 'desc' }
        })
      ]);

      if (!seller) return res.status(404).json({ error: 'Seller not found', errorKey: 'err_seller_not_found' });

      const byKind = latestDocsByKind(docs);
      res.json({
        seller,
        profile: serializeProfile(profile),
        documents: [...byKind.values()].map((d) => ({
          id: d.id,
          kind: d.kind,
          status: d.status,
          rejectReason: d.rejectReason,
          createdAt: d.createdAt,
          mimeType: d.mimeType,
          byteSize: d.byteSize
        })),
        terms: latestTerms
          ? {
              termsVersion: latestTerms.termsVersion,
              acceptedAt: latestTerms.acceptedAt,
              locale: latestTerms.locale
            }
          : null,
        currentTermsVersion: CURRENT_TERMS_VERSION,
        canPublishProducts: seller.verificationStatus === 'APPROVED' && !seller.suspendedAt && !seller.archivedAt && seller.isActive
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load KYC' });
    }
  }

  /** PUT /api/seller/kyc/profile — upsert steps 1–3 fields */
  static async upsertProfile(req: Request, res: Response) {
    try {
      const sellerId = staffSellerId(req);
      if (!sellerId) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });

      const seller = await prisma.seller.findUnique({
        where: { id: sellerId },
        select: { verificationStatus: true, suspendedAt: true }
      });
      if (!seller) return res.status(404).json({ error: 'Seller not found' });
      if (seller.suspendedAt || seller.verificationStatus === 'SUSPENDED') {
        return res.status(403).json({ error: 'Account suspended', errorKey: 'err_seller_suspended' });
      }
      if (seller.verificationStatus === 'PENDING_REVIEW') {
        return res.status(400).json({
          error: 'KYC is pending review — wait for a decision or rejection before editing.',
          errorKey: 'err_kyc_pending'
        });
      }

      const b = req.body || {};
      const accountType = String(b.accountType || '').toUpperCase();
      if (accountType !== 'INDIVIDUAL' && accountType !== 'COMPANY') {
        return res.status(400).json({ error: 'accountType must be INDIVIDUAL or COMPANY', errorKey: 'err_kyc_account_type' });
      }
      const legalFullName = String(b.legalFullName || '').trim();
      if (legalFullName.length < 5) {
        return res.status(400).json({ error: 'Full legal name is required', errorKey: 'err_kyc_legal_name' });
      }
      const dobRaw = String(b.dateOfBirth || '').trim();
      const dateOfBirth = new Date(dobRaw);
      if (!dobRaw || Number.isNaN(dateOfBirth.getTime())) {
        return res.status(400).json({ error: 'Valid dateOfBirth required (YYYY-MM-DD)', errorKey: 'err_kyc_dob' });
      }
      const phoneE164 = String(b.phoneE164 || '').replace(/\s+/g, '');
      if (!/^\+?\d{10,15}$/.test(phoneE164)) {
        return res.status(400).json({ error: 'Valid phoneE164 required', errorKey: 'err_kyc_phone' });
      }
      const staffPhone = String(
        (req as any).user?.phoneNumber || (req as any).user?.phone || ''
      ).replace(/\s+/g, '');
      const digits = (s: string) => s.replace(/\D/g, '');
      // Require match when staff has a verified phone on the session.
      if (
        (req as any).user?.phoneVerified &&
        staffPhone &&
        digits(phoneE164) !== digits(staffPhone)
      ) {
        return res.status(400).json({
          error: 'KYC phone must match your verified staff phone.',
          errorKey: 'err_kyc_phone_mismatch'
        });
      }

      let nationalIdNumber: string | null = null;
      if (b.nationalIdNumber != null && String(b.nationalIdNumber).trim()) {
        nationalIdNumber = String(b.nationalIdNumber).replace(/\D/g, '');
        if (!/^\d{12}$/.test(nationalIdNumber)) {
          return res.status(400).json({ error: 'National ID must be 12 digits', errorKey: 'err_kyc_national_id' });
        }
      }

      let walletRail: string | null = null;
      if (b.walletRail) {
        const w = String(b.walletRail).toUpperCase();
        if (!['FIB', 'FASTPAY', 'ZAINCASH'].includes(w)) {
          return res.status(400).json({ error: 'Invalid walletRail', errorKey: 'err_kyc_wallet' });
        }
        walletRail = w;
      }

      const onboardingStep = Math.min(4, Math.max(1, Number(b.onboardingStep) || 1));

      const data: any = {
        accountType,
        onboardingStep,
        legalFullName,
        dateOfBirth,
        phoneE164,
        phoneVerifiedAt: b.phoneVerifiedAt ? new Date(b.phoneVerifiedAt) : undefined,
        walletRail: walletRail as any,
        walletNumber: b.walletNumber != null ? String(b.walletNumber).trim().slice(0, 64) : undefined,
        nationalIdNumber,
        governorate: b.governorate != null ? String(b.governorate).trim().slice(0, 80) : undefined,
        city: b.city != null ? String(b.city).trim().slice(0, 80) : undefined,
        district: b.district != null ? String(b.district).trim().slice(0, 80) : undefined,
        addressDetail: b.addressDetail != null ? String(b.addressDetail).trim().slice(0, 500) : undefined,
        tradeName: b.tradeName != null ? String(b.tradeName).trim().slice(0, 200) : undefined,
        storeAddress: b.storeAddress != null ? String(b.storeAddress).trim().slice(0, 500) : undefined,
        storeLat: b.storeLat != null && b.storeLat !== '' ? Number(b.storeLat) : undefined,
        storeLng: b.storeLng != null && b.storeLng !== '' ? Number(b.storeLng) : undefined
      };

      // Clear undefined so Prisma update doesn't wipe with undefined incorrectly — use explicit nulls where needed
      Object.keys(data).forEach((k) => data[k] === undefined && delete data[k]);

      const profile = await prisma.sellerKycProfile.upsert({
        where: { sellerId },
        create: { sellerId, ...data },
        update: data
      });

      if (seller.verificationStatus === 'REJECTED' || seller.verificationStatus === 'APPROVED') {
        // Editing after reject → DRAFT until resubmit; keep rejectionReason + fixIssues for hub.
        if (seller.verificationStatus === 'REJECTED') {
          await prisma.seller.update({
            where: { id: sellerId },
            data: { verificationStatus: 'DRAFT' }
          });
        }
      }

      res.json({ profile: serializeProfile(profile) });
    } catch (err: any) {
      if (String(err?.code) === 'P2002') {
        return res.status(409).json({ error: 'National ID already registered', errorKey: 'err_kyc_national_id_taken' });
      }
      res.status(500).json({ error: err.message || 'Failed to save KYC profile' });
    }
  }

  /** POST /api/seller/kyc/documents — { kind, image: dataUrl, cameraCapture?: bool } */
  static async uploadDocument(req: Request, res: Response) {
    try {
      const sellerId = staffSellerId(req);
      if (!sellerId) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });

      const seller = await prisma.seller.findUnique({
        where: { id: sellerId },
        select: { verificationStatus: true, suspendedAt: true }
      });
      if (!seller || seller.suspendedAt) {
        return res.status(403).json({ error: 'Not allowed', errorKey: 'err_forbidden' });
      }
      if (seller.verificationStatus === 'PENDING_REVIEW') {
        return res.status(400).json({ error: 'KYC pending review', errorKey: 'err_kyc_pending' });
      }

      const kind = String(req.body?.kind || '').toUpperCase();
      if (!DOC_KINDS.has(kind)) {
        return res.status(400).json({ error: 'Invalid document kind', errorKey: 'err_kyc_doc_kind' });
      }
      const captureHdr = String(req.headers['x-kyc-capture'] || '').toLowerCase();
      const cameraOk =
        req.body?.cameraCapture === true || captureHdr === 'camera';
      const cameraRequiredKinds = new Set([
        'NATIONAL_ID_FRONT',
        'NATIONAL_ID_BACK',
        'RESIDENCE_CARD_FRONT',
        'RESIDENCE_CARD_BACK',
        'SELFIE_WITH_ID'
      ]);
      if (cameraRequiredKinds.has(kind) && !cameraOk) {
        return res.status(400).json({
          error:
            kind === 'SELFIE_WITH_ID'
              ? 'Selfie with ID must be captured from the camera (gallery disabled).'
              : 'ID / residence card photos must be captured from the camera (gallery disabled).',
          errorKey:
            kind === 'SELFIE_WITH_ID' ? 'err_kyc_selfie_camera' : 'err_kyc_id_camera'
        });
      }

      const captureSourceRaw = String(req.body?.captureSource || '').trim().toLowerCase();
      const captureSource =
        captureSourceRaw === 'gallery' || captureSourceRaw === 'camera'
          ? captureSourceRaw
          : cameraOk
            ? 'camera'
            : 'unknown';
      if (cameraRequiredKinds.has(kind) && captureSource === 'gallery') {
        return res.status(400).json({
          error: 'Gallery upload is not allowed for ID / selfie KYC documents.',
          errorKey: 'err_kyc_id_camera'
        });
      }
      const clientQuality = String(req.body?.clientQuality || 'ok').trim().slice(0, 32);
      const ocrNationalIdHint = String(req.body?.ocrNationalIdHint || '')
        .replace(/\D/g, '')
        .slice(0, 12);

      const buf = parseDataUrlOrBuffer(req.body?.image ?? req.body?.dataUrl);
      if (!buf) {
        return res.status(400).json({ error: 'Image data required', errorKey: 'err_kyc_image' });
      }

      // Best-effort: reject obvious gallery-editor Softwares on selfie (not court-grade).
      if (kind === 'SELFIE_WITH_ID') {
        try {
          const sharp = (await import('sharp')).default;
          const meta = await sharp(buf, { failOn: 'none' }).metadata();
          const soft = String((meta as any).exif ? '' : '') + String((meta as any).software || '');
          // sharp rarely exposes Software; scan raw for common editor markers
          const head = buf.subarray(0, Math.min(buf.length, 65536)).toString('latin1');
          if (/photoshop|snapseed|picsart|lightroom|gallery/i.test(head + soft)) {
            return res.status(400).json({
              error: 'Selfie looks edited — capture a fresh camera photo.',
              errorKey: 'err_kyc_selfie_edited'
            });
          }
        } catch {
          /* ignore metadata failures */
        }
      }

      const saved = await persistKycImage({ sellerId, kind, data: buf });

      await prisma.sellerKycDocument.updateMany({
        where: { sellerId, kind: kind as any, status: { in: ['UPLOADED', 'REJECTED', 'ACCEPTED'] } },
        data: { status: 'SUPERSEDED' }
      });

      const doc = await prisma.sellerKycDocument.create({
        data: {
          sellerId,
          kind: kind as any,
          status: 'UPLOADED',
          storageKey: saved.storageKey,
          mimeType: saved.mimeType,
          byteSize: saved.byteSize,
          sha256: saved.sha256,
          uploadedByStaffId: staffId(req)
        }
      });

      await writeSellerForensic({
        sellerId,
        action: 'KYC_DOC_UPLOAD',
        req,
        sellerStaffId: staffId(req),
        entityType: 'SellerKycDocument',
        entityId: doc.id,
        metadata: {
          kind,
          captureSource,
          clientQuality,
          ocrNationalIdHint: ocrNationalIdHint || null,
          sha256: saved.sha256,
          byteSize: saved.byteSize
        }
      });

      if (seller.verificationStatus === 'REJECTED') {
        // Keep rejectionReason + fixIssues until successful resubmit.
        await prisma.seller.update({
          where: { id: sellerId },
          data: { verificationStatus: 'DRAFT' }
        });
      }

      res.status(201).json({
        document: {
          id: doc.id,
          kind: doc.kind,
          status: doc.status,
          createdAt: doc.createdAt,
          mimeType: doc.mimeType,
          byteSize: doc.byteSize,
          captureSource,
          clientQuality,
          ocrNationalIdHint: ocrNationalIdHint || null
        }
      });
    } catch (err: any) {
      const status = err.status || 500;
      if (status >= 500) {
        await recordKycUploadFail({
          sellerId: staffSellerId(req),
          staffId: staffId(req),
          errorKey: err.errorKey || 'err_kyc_upload',
          message: err.message || 'Upload failed'
        });
      }
      res.status(status).json({ error: err.message || 'Upload failed', errorKey: err.errorKey });
    }
  }

  /** POST /api/seller/kyc/terms — accept liability */
  static async acceptTerms(req: Request, res: Response) {
    try {
      const sellerId = staffSellerId(req);
      if (!sellerId) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });

      const docsAuthenticOk = req.body?.docsAuthenticOk === true;
      const liabilityOk = req.body?.liabilityOk === true;
      if (!docsAuthenticOk || !liabilityOk) {
        return res.status(400).json({
          error: 'Both legal checkboxes must be accepted',
          errorKey: 'err_kyc_terms_required'
        });
      }
      const termsVersion = String(req.body?.termsVersion || CURRENT_TERMS_VERSION).trim() || CURRENT_TERMS_VERSION;
      const locale = String(req.body?.locale || 'en').trim().slice(0, 8) || 'en';
      const device = deviceFromRequest(req);
      const acceptedAt = new Date();

      const row = await prisma.sellerLegalAcceptance.create({
        data: {
          sellerId,
          sellerStaffId: staffId(req),
          termsVersion,
          locale,
          docsAuthenticOk: true,
          liabilityOk: true,
          acceptedAt,
          ipAddress: device.ipAddress,
          userAgent: device.userAgent,
          deviceId: device.deviceId,
          deviceModel: device.deviceModel,
          osVersion: device.osVersion
        }
      });

      await writeSellerForensic({
        sellerId,
        action: 'TERMS_ACCEPT',
        req,
        sellerStaffId: staffId(req),
        termsVersion,
        metadata: { locale, acceptanceId: row.id }
      });

      res.status(201).json({ acceptance: row, currentTermsVersion: CURRENT_TERMS_VERSION });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to accept terms' });
    }
  }

  /** POST /api/seller/kyc/submit — move to PENDING_REVIEW */
  static async submit(req: Request, res: Response) {
    try {
      const sellerId = staffSellerId(req);
      if (!sellerId) return res.status(401).json({ error: 'Unauthorized', errorKey: 'err_unauthorized' });

      const [seller, profile, docs, terms] = await Promise.all([
        prisma.seller.findUnique({ where: { id: sellerId } }),
        prisma.sellerKycProfile.findUnique({ where: { sellerId } }),
        prisma.sellerKycDocument.findMany({
          where: { sellerId, status: { in: ['UPLOADED', 'ACCEPTED'] } },
          orderBy: { createdAt: 'desc' }
        }),
        prisma.sellerLegalAcceptance.findFirst({
          where: { sellerId, termsVersion: CURRENT_TERMS_VERSION },
          orderBy: { acceptedAt: 'desc' }
        })
      ]);

      if (!seller) return res.status(404).json({ error: 'Seller not found' });
      if (seller.suspendedAt) {
        return res.status(403).json({ error: 'Suspended', errorKey: 'err_seller_suspended' });
      }
      if (!profile) {
        return res.status(400).json({ error: 'Complete KYC profile first', errorKey: 'err_kyc_profile_required' });
      }
      if (!profile.nationalIdNumber || !/^\d{12}$/.test(profile.nationalIdNumber)) {
        return res.status(400).json({ error: '12-digit national ID required', errorKey: 'err_kyc_national_id' });
      }
      if (!profile.governorate || !profile.city || !profile.addressDetail) {
        return res.status(400).json({ error: 'Residence address fields required', errorKey: 'err_kyc_address' });
      }
      if (profile.accountType === 'COMPANY') {
        if (!profile.tradeName || !profile.storeAddress || profile.storeLat == null || profile.storeLng == null) {
          return res.status(400).json({ error: 'Company trade name, address, and GPS required', errorKey: 'err_kyc_company' });
        }
      }
      if (!terms) {
        return res.status(400).json({
          error: `Accept terms ${CURRENT_TERMS_VERSION} before submit`,
          errorKey: 'err_kyc_terms_required'
        });
      }

      const byKind = latestDocsByKind(docs);
      const missing: string[] = [];
      for (const k of REQUIRED_ALL) {
        if (!byKind.has(k)) missing.push(k);
      }
      if (profile.accountType === 'COMPANY') {
        // At least one company cert
        if (!REQUIRED_COMPANY.some((k) => byKind.has(k))) {
          missing.push('COMPANY_INCORPORATION_OR_COMMERCIAL_LICENSE');
        }
      }
      if (missing.length) {
        return res.status(400).json({
          error: 'Missing required documents',
          errorKey: 'err_kyc_docs_missing',
          missing
        });
      }

      const updated = await prisma.seller.update({
        where: { id: sellerId },
        data: {
          verificationStatus: 'PENDING_REVIEW',
          rejectionReason: null,
          phone: profile.phoneE164
        },
        select: {
          id: true,
          verificationStatus: true,
          rejectionReason: true
        }
      });

      await prisma.sellerKycProfile.update({
        where: { sellerId },
        data: {
          submittedAt: new Date(),
          onboardingStep: 4,
          fixIssues: Prisma.DbNull
        }
      });

      await writeSellerForensic({
        sellerId,
        action: 'KYC_SUBMIT',
        req,
        sellerStaffId: staffId(req),
        termsVersion: CURRENT_TERMS_VERSION,
        metadata: {
          accountType: profile.accountType,
          documentKinds: [...byKind.keys()]
        }
      });

      res.json({ seller: updated });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Submit failed' });
    }
  }

  // ─── Platform review ───────────────────────────────────────────────

  static async listPending(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      const status = String(req.query.status || 'PENDING_REVIEW').toUpperCase();
      const allowed = new Set(['PENDING_REVIEW', 'REJECTED', 'APPROVED', 'SUSPENDED', 'DRAFT', 'ALL']);
      if (!allowed.has(status)) {
        return res.status(400).json({ error: 'Invalid status filter' });
      }
      const where =
        status === 'ALL'
          ? {}
          : { verificationStatus: status as any };

      const sellers = await prisma.seller.findMany({
        where,
        orderBy: { updatedAt: 'desc' },
        take: 100,
        select: {
          id: true,
          name: true,
          phone: true,
          verificationStatus: true,
          rejectionReason: true,
          verifiedAt: true,
          suspendedAt: true,
          createdAt: true,
          updatedAt: true,
          kycProfile: true
        }
      });

      res.json({
        items: sellers.map((s) => ({
          ...s,
          kycProfile: serializeProfile(s.kycProfile)
        }))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'List failed' });
    }
  }

  static async getSellerKyc(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      const sellerId = String(req.params.sellerId || '').trim();
      try {
        const { migrateIdCardSettingsToKyc } = await import('../services/kycMigrateSettings.js');
        await migrateIdCardSettingsToKyc(sellerId);
      } catch {
        /* non-fatal */
      }

      const [seller, profile, docs, terms, forensic] = await Promise.all([
        prisma.seller.findUnique({
          where: { id: sellerId },
          select: {
            id: true,
            name: true,
            phone: true,
            verificationStatus: true,
            rejectionReason: true,
            verifiedAt: true,
            verifiedByOperatorId: true,
            suspendedAt: true,
            suspendedReason: true,
            isActive: true,
            archivedAt: true
          }
        }),
        prisma.sellerKycProfile.findUnique({ where: { sellerId } }),
        prisma.sellerKycDocument.findMany({
          where: { sellerId },
          orderBy: { createdAt: 'desc' },
          take: 60
        }),
        prisma.sellerLegalAcceptance.findMany({
          where: { sellerId },
          orderBy: { acceptedAt: 'desc' },
          take: 10
        }),
        prisma.sellerForensicEvent.findMany({
          where: { sellerId },
          orderBy: { createdAt: 'desc' },
          take: 30
        })
      ]);

      if (!seller) return res.status(404).json({ error: 'Seller not found' });

      const active = docs.filter((d) => d.status !== 'SUPERSEDED');
      const uploadMetaByDocId = new Map<string, Record<string, unknown>>();
      let latestOcrHint: string | null = null;
      for (const ev of forensic) {
        if (String(ev.action) !== 'KYC_DOC_UPLOAD') continue;
        const meta = (ev.metadata || {}) as Record<string, unknown>;
        const docId = String(ev.entityId || '');
        if (docId && !uploadMetaByDocId.has(docId)) {
          uploadMetaByDocId.set(docId, meta);
        }
        const hint = String(meta.ocrNationalIdHint || '').replace(/\D/g, '');
        if (!latestOcrHint && hint.length === 12) latestOcrHint = hint;
      }
      const typedNationalId = String(profile?.nationalIdNumber || '').replace(/\D/g, '');
      res.json({
        seller,
        profile: serializeProfile(profile),
        documents: active.map((d) => {
          const meta = uploadMetaByDocId.get(d.id) || {};
          return {
            id: d.id,
            kind: d.kind,
            status: d.status,
            rejectReason: d.rejectReason,
            createdAt: d.createdAt,
            mimeType: d.mimeType,
            byteSize: d.byteSize,
            sha256: d.sha256,
            captureSource: meta.captureSource || null,
            clientQuality: meta.clientQuality || null,
            ocrNationalIdHint: meta.ocrNationalIdHint || null,
            // Relative path only — requires platform Bearer. Never return api.* signed URLs.
            mediaPath: `/api/platform/kyc/sellers/${sellerId}/documents/${d.id}/file`
          };
        }),
        captureAssist: {
          ocrNationalIdHint: latestOcrHint,
          typedNationalId: typedNationalId || null,
          nationalIdMismatch:
            !!latestOcrHint &&
            !!typedNationalId &&
            latestOcrHint !== typedNationalId
        },
        legalAcceptances: terms,
        forensicEvents: forensic
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Load failed' });
    }
  }

  static async approve(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      const sellerId = String(req.params.sellerId || '').trim();
      const operatorId = String(platformActor(req).id || '');

      const updated = await prisma.seller.update({
        where: { id: sellerId },
        data: {
          verificationStatus: 'APPROVED',
          rejectionReason: null,
          verifiedAt: new Date(),
          verifiedByOperatorId: operatorId,
          suspendedAt: null,
          suspendedReason: null,
          suspendedByOperatorId: null,
          isActive: true
        },
        select: {
          id: true,
          verificationStatus: true,
          verifiedAt: true,
          verifiedByOperatorId: true
        }
      });

      await prisma.sellerKycDocument.updateMany({
        where: { sellerId, status: 'UPLOADED' },
        data: { status: 'ACCEPTED' }
      });

      await prisma.sellerKycProfile.updateMany({
        where: { sellerId },
        data: { fixIssues: Prisma.DbNull }
      });

      await writeSellerForensic({
        sellerId,
        action: 'KYC_APPROVE',
        req,
        operatorId,
        metadata: {}
      });

      try {
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        void notifySellerStaff({
          sellerId,
          type: 'kyc',
          title: 'KYC approved',
          body: 'Your seller verification was approved. You can publish products.',
          payload: { status: 'APPROVED' }
        });
      } catch {
        /* optional */
      }

      res.json({ seller: updated });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Approve failed' });
    }
  }

  static async reject(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      const sellerId = String(req.params.sellerId || '').trim();
      const reason = String(req.body?.rejectionReason || '').trim();
      if (reason.length < 3) {
        return res.status(400).json({ error: 'rejectionReason required', errorKey: 'err_kyc_reject_reason' });
      }
      const operatorId = String(platformActor(req).id || '');
      const parsed = parseKycFixIssues(req.body);
      if (parsed.error) {
        return res.status(400).json({
          error: parsed.error,
          errorKey: 'err_kyc_fix_issues_invalid'
        });
      }
      const issues: KycFixIssue[] = parsed.issues;
      if (!issues.length) {
        return res.status(400).json({
          error: 'At least one fix issue or faultyKinds required',
          errorKey: 'err_kyc_fix_issues_required'
        });
      }

      const updated = await prisma.seller.update({
        where: { id: sellerId },
        data: {
          verificationStatus: 'REJECTED',
          rejectionReason: reason.slice(0, 1000),
          verifiedAt: null,
          verifiedByOperatorId: null
        },
        select: { id: true, verificationStatus: true, rejectionReason: true }
      });

      await prisma.sellerKycProfile.updateMany({
        where: { sellerId },
        data: { fixIssues: issues as any }
      });

      const docIssues = issues.filter((i) => i.scope === 'document');
      for (const issue of docIssues) {
        const rejectReason = (issue.note || defaultRejectLabel(issue.code)).slice(0, 500);
        await prisma.sellerKycDocument.updateMany({
          where: {
            sellerId,
            kind: issue.target as any,
            status: { in: ['UPLOADED', 'ACCEPTED'] }
          },
          data: { status: 'REJECTED', rejectReason }
        });
      }

      await writeSellerForensic({
        sellerId,
        action: 'KYC_REJECT',
        req,
        operatorId,
        metadata: {
          reason,
          issues,
          faultyKinds: docIssues.map((i) => i.target)
        }
      });

      try {
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        void notifySellerStaff({
          sellerId,
          type: 'kyc',
          title: 'پێویستە زانیارییەکانت ڕاست بکەیتەوە',
          body: reason.slice(0, 180),
          payload: {
            status: 'REJECTED',
            issueCodes: issues.map((i) => i.code)
          }
        });
      } catch {
        /* optional */
      }

      res.json({
        seller: updated,
        fixIssues: issues
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Reject failed' });
    }
  }

  static async suspend(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      const sellerId = String(req.params.sellerId || '').trim();
      const reason = String(req.body?.reason || req.body?.suspendedReason || 'Suspended by platform').trim();
      const operatorId = String(platformActor(req).id || '');

      const updated = await prisma.$transaction(async (tx) => {
        const seller = await tx.seller.update({
          where: { id: sellerId },
          data: {
            verificationStatus: 'SUSPENDED',
            suspendedAt: new Date(),
            suspendedReason: reason.slice(0, 1000),
            suspendedByOperatorId: operatorId,
            isActive: false
          },
          select: {
            id: true,
            verificationStatus: true,
            suspendedAt: true,
            suspendedReason: true
          }
        });
        await tx.product.updateMany({
          where: { sellerId, isAvailable: true },
          data: { isAvailable: false }
        });
        return seller;
      });

      await writeSellerForensic({
        sellerId,
        action: 'SELLER_SUSPEND',
        req,
        operatorId,
        metadata: { reason }
      });

      res.json({ seller: updated });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Suspend failed' });
    }
  }

  /**
   * GET /api/platform/kyc/sellers/:sellerId/documents/:docId/file
   * Bearer platform auth only — never open in a browser tab on api.*.
   */
  static async servePlatformDocument(req: Request, res: Response) {
    try {
      if (!operatorCanReview(req)) {
        return res.status(403).json({ error: 'KYC review permission required', errorKey: 'err_kyc_review_forbidden' });
      }
      if (isBrowserDocumentNav(req)) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      const sellerId = String(req.params.sellerId || '').trim();
      const docId = String(req.params.docId || '').trim();
      if (!sellerId || !docId) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      const doc = await prisma.sellerKycDocument.findFirst({
        where: { id: docId, sellerId },
        select: { storageKey: true, mimeType: true, status: true }
      });
      if (!doc || doc.status === 'SUPERSEDED') {
        return res.status(404).type('text/plain').send('Not Found');
      }
      const abs = kycAbsPath(doc.storageKey);
      if (!abs || !fs.existsSync(abs)) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      res.setHeader('Cache-Control', 'private, no-store');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.setHeader('Content-Disposition', 'inline');
      res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
      if (doc.mimeType) res.type(doc.mimeType);
      return res.sendFile(abs);
    } catch (err: any) {
      return res.status(500).type('text/plain').send('Error');
    }
  }

  /**
   * Legacy HMAC path — still gated; browser document navigation always 404.
   * Prefer servePlatformDocument for operators.
   */
  static async servePrivate(req: Request, res: Response) {
    try {
      if (isBrowserDocumentNav(req)) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      // Prefer regex capture from `app.get(/^\/api\/kyc-private\/(.+)/, …)`.
      const captured = (req.params as any)?.[0] || (req.params as any)?.['0'];
      let storageKey = '';
      if (typeof captured === 'string' && captured.length) {
        storageKey = captured.split('/').map(decodeURIComponent).join('/');
      } else {
        const rawPath = String(req.path || req.url || '').split('?')[0];
        storageKey = rawPath
          .replace(/^\/api\/kyc-private\/?/, '')
          .split('/')
          .map(decodeURIComponent)
          .join('/');
      }
      if (!storageKey.startsWith('kyc/')) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      const status = verifyKycSignature(storageKey, req.query.exp, req.query.sig);
      if (status === 'missing' || status === 'invalid') {
        return res.status(403).type('text/plain').send('Forbidden');
      }
      if (status === 'expired') {
        return res.status(410).type('text/plain').send('Gone');
      }
      const abs = kycAbsPath(storageKey);
      if (!abs || !fs.existsSync(abs)) {
        return res.status(404).type('text/plain').send('Not Found');
      }
      res.setHeader('Cache-Control', 'private, no-store');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.setHeader('Content-Disposition', 'inline');
      return res.sendFile(abs);
    } catch (err: any) {
      return res.status(500).type('text/plain').send('Error');
    }
  }
}
