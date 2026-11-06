/** Camera-required KYC document kinds (gallery blocked). */
export const KYC_CAMERA_REQUIRED_KINDS = new Set([
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID'
]);

export type KycCaptureGateOk = {
  ok: true;
  captureSource: 'camera' | 'gallery' | 'unknown';
};

export type KycCaptureGateFail = {
  ok: false;
  status: 400;
  error: string;
  errorKey: string;
};

export function evaluateKycCaptureGate(opts: {
  kind: string;
  cameraCapture?: unknown;
  captureHeader?: string;
  captureSource?: unknown;
}): KycCaptureGateOk | KycCaptureGateFail {
  const kind = String(opts.kind || '').toUpperCase();
  const captureHdr = String(opts.captureHeader || '').toLowerCase();
  const cameraOk = opts.cameraCapture === true || captureHdr === 'camera';
  const required = KYC_CAMERA_REQUIRED_KINDS.has(kind);

  if (required && !cameraOk) {
    return {
      ok: false,
      status: 400,
      error:
        kind === 'SELFIE_WITH_ID'
          ? 'Selfie with ID must be captured from the camera (gallery disabled).'
          : 'ID / residence card photos must be captured from the camera (gallery disabled).',
      errorKey: kind === 'SELFIE_WITH_ID' ? 'err_kyc_selfie_camera' : 'err_kyc_id_camera'
    };
  }

  const captureSourceRaw = String(opts.captureSource || '').trim().toLowerCase();
  const captureSource =
    captureSourceRaw === 'gallery' || captureSourceRaw === 'camera'
      ? captureSourceRaw
      : cameraOk
        ? 'camera'
        : 'unknown';

  if (required && captureSource === 'gallery') {
    return {
      ok: false,
      status: 400,
      error: 'Gallery upload is not allowed for ID / selfie KYC documents.',
      errorKey: 'err_kyc_id_camera'
    };
  }

  return { ok: true, captureSource };
}

/** Stable assist payload for platform KYC detail (never undefined fields). */
export function buildCaptureAssist(opts: {
  latestOcrHint: string | null;
  typedNationalId: string | null;
}): {
  ocrNationalIdHint: string | null;
  typedNationalId: string | null;
  nationalIdMismatch: boolean;
} {
  const hint = opts.latestOcrHint && opts.latestOcrHint.length === 12 ? opts.latestOcrHint : null;
  const typed =
    opts.typedNationalId && opts.typedNationalId.replace(/\D/g, '').length
      ? opts.typedNationalId.replace(/\D/g, '')
      : null;
  return {
    ocrNationalIdHint: hint,
    typedNationalId: typed,
    nationalIdMismatch: !!hint && !!typed && hint !== typed
  };
}
