# Admin — supplier ID / KYC media

**Status:** shipped via private KYC documents (not settings KV).

## Where to review

Open **Admin → KYC review** for a seller. Images load in-app with platform Bearer (`GET /api/platform/kyc/sellers/:id/documents/:docId/file`). Never open `api.*` URLs in a browser tab.

## Legacy settings keys

`seller:{sellerId}:idCardFront` / `idCardBack` were interim. Runtime migrates them into `SellerKycDocument` (`kycMigrateSettings`). Do not build new UI on those settings keys.

## Capture assist

Platform KYC detail may include `captureAssist` (OCR hint vs typed national ID) and per-document `captureSource` / `clientQuality` from forensic `KYC_DOC_UPLOAD` events.
