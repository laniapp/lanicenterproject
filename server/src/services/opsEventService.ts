/**
 * Append-only OPS service telemetry. Never stores OTP plaintext.
 */
import crypto from 'crypto';
import { prisma } from '../db.js';
import { normalizeIraqPhone } from './otpService.js';

export function hashPhoneForOps(phoneRaw: string | null | undefined): string | null {
  const phone = normalizeIraqPhone(String(phoneRaw || ''));
  if (!phone || phone.length < 10) return null;
  return crypto.createHash('sha256').update(phone).digest('hex');
}

export function maskPhoneForOps(phoneRaw: string | null | undefined): string | null {
  const phone = normalizeIraqPhone(String(phoneRaw || ''));
  if (!phone || phone.length < 4) return null;
  return `****${phone.slice(-4)}`;
}

export type OpsEventInput = {
  kind: string;
  app?: string | null;
  purpose?: string | null;
  phone?: string | null;
  buyerId?: string | null;
  sellerId?: string | null;
  staffId?: string | null;
  success?: boolean;
  errorKey?: string | null;
  channel?: string | null;
  meta?: Record<string, unknown> | null;
};

export async function recordOpsServiceEvent(input: OpsEventInput): Promise<void> {
  try {
    await prisma.opsServiceEvent.create({
      data: {
        kind: String(input.kind || '').trim().slice(0, 80) || 'unknown',
        app: input.app ? String(input.app).trim().slice(0, 40) : null,
        purpose: input.purpose ? String(input.purpose).trim().slice(0, 40) : null,
        phoneMask: maskPhoneForOps(input.phone),
        phoneHash: hashPhoneForOps(input.phone),
        buyerId: input.buyerId ? String(input.buyerId).trim() : null,
        sellerId: input.sellerId ? String(input.sellerId).trim() : null,
        staffId: input.staffId ? String(input.staffId).trim() : null,
        success: Boolean(input.success),
        errorKey: input.errorKey ? String(input.errorKey).trim().slice(0, 80) : null,
        channel: input.channel ? String(input.channel).trim().slice(0, 40) : null,
        meta: (input.meta ?? undefined) as object | undefined
      }
    });
  } catch (err) {
    console.warn('[ops-event] write failed', err instanceof Error ? err.message : err);
  }
}

export async function recordPaymentWebhookFail(
  provider: string,
  err: unknown
): Promise<void> {
  await recordOpsServiceEvent({
    kind: 'payment.webhook_fail',
    app: 'system',
    success: false,
    errorKey: 'err_payment_webhook',
    channel: provider,
    meta: {
      message: err instanceof Error ? err.message : String(err || 'unknown')
    }
  });
}

export async function recordKycUploadFail(opts: {
  sellerId?: string | null;
  staffId?: string | null;
  errorKey?: string | null;
  message?: string | null;
}): Promise<void> {
  await recordOpsServiceEvent({
    kind: 'kyc.upload_fail',
    app: 'supplier',
    sellerId: opts.sellerId,
    staffId: opts.staffId,
    success: false,
    errorKey: opts.errorKey || 'err_kyc_upload',
    meta: opts.message ? { message: opts.message.slice(0, 400) } : null
  });
}
