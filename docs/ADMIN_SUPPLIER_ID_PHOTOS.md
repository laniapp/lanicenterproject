# Admin follow-up — supplier ID card photos

**Status:** supplier capture + settings storage shipped; admin UI pending.

When working on **`area/admin`**, add a supplier-information window that shows:

| Setting key | Meaning |
|-------------|---------|
| `idCardFront` | Cropped front of national ID / passport |
| `idCardBack` | Cropped back |

Stored as `seller:{sellerId}:idCardFront` / `idCardBack`. Uploaded from supplier Account / Store settings via `POST /api/settings` (data URL → `brand/id-card-*`). See `TENANT_SETTING_KEYS` and `server/docs/db.md`.
