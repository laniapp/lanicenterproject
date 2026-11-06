import assert from 'node:assert/strict';
import { buildCaptureAssist, evaluateKycCaptureGate } from './kycCaptureGate.js';

assert.equal(
  evaluateKycCaptureGate({ kind: 'NATIONAL_ID_FRONT', cameraCapture: false }).ok,
  false
);
assert.equal(
  (evaluateKycCaptureGate({ kind: 'NATIONAL_ID_FRONT', cameraCapture: false }) as any).errorKey,
  'err_kyc_id_camera'
);

assert.equal(
  evaluateKycCaptureGate({
    kind: 'NATIONAL_ID_FRONT',
    cameraCapture: true,
    captureSource: 'gallery'
  }).ok,
  false
);

assert.equal(
  evaluateKycCaptureGate({
    kind: 'SELFIE_WITH_ID',
    cameraCapture: false
  }).ok,
  false
);

const ok = evaluateKycCaptureGate({
  kind: 'NATIONAL_ID_FRONT',
  cameraCapture: true,
  captureHeader: 'camera'
});
assert.equal(ok.ok, true);
if (ok.ok) assert.equal(ok.captureSource, 'camera');

assert.equal(
  evaluateKycCaptureGate({
    kind: 'COMPANY_INCORPORATION',
    cameraCapture: false,
    captureSource: 'gallery'
  }).ok,
  true
);

const assist = buildCaptureAssist({
  latestOcrHint: '123456789012',
  typedNationalId: '999999999999'
});
assert.equal(assist.nationalIdMismatch, true);
assert.equal(assist.ocrNationalIdHint, '123456789012');

const empty = buildCaptureAssist({ latestOcrHint: null, typedNationalId: null });
assert.equal(empty.nationalIdMismatch, false);
assert.equal(empty.ocrNationalIdHint, null);

console.log('kycCaptureGate.test.ts: ok');
