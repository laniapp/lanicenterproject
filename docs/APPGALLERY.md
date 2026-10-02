# Huawei AppGallery publish (Lani Center)

Official store for Huawei phones without Google Play. Honor-with-GMS can use Play; Huawei needs AppGallery or website APK.

## Status kit (local)

| Path | Purpose |
|------|---------|
| `secrets/appgallery-assets/` | Icons (216/512/1024), portrait screenshots, listings |
| `secrets/appgallery-assets/FINGERPRINTS.md` | SHA-256 to paste in AGC |
| `secrets/appgallery-assets/listings.json` | Names, descriptions, privacy URL |
| `secrets/appgallery-assets/credentials.example.env` | API credential template |
| `scripts/publish-appgallery.mjs` | Upload APK via Connect Publishing API |

## One-time console setup

1. Register / sign in: [Huawei Developers](https://developer.huawei.com/consumer/en/) → AppGallery Connect.
2. Create **three** Android apps (package type **APK**):
   - `com.lanicenter.app` — Lani Center
   - `com.lanicenter.supplier` — Lani Center Supplier
   - `com.lanicenter.admin` — Lani Center Admin
3. For each app → **App information** → paste SHA-256 from `FINGERPRINTS.md`.
4. Fill listing from `listings.json` (icon `icon-216.png`, ≥3 screenshots, privacy `https://lanicenter.com/privacy`).
5. **Users and permissions → Connect API** → create client → copy `client_id` / `client_secret` into `secrets/appgallery-assets/credentials.env`.
6. Set `AGC_APP_ID_BUYER` / `_SUPPLIER` / `_ADMIN` from each app’s App ID.

## Upload APK (API)

```powershell
# dry-run (checks paths)
node D:\lanicenterproject\scripts\publish-appgallery.mjs --dry-run

# upload packages only (no review submit)
node D:\lanicenterproject\scripts\publish-appgallery.mjs

# upload + submit for review
node D:\lanicenterproject\scripts\publish-appgallery.mjs --submit
```

Use the stable release APKs already published under `server/public/*/releases/` (same builds as website downloads).

## Notes

- HMS Core is **not** required to list; our builds already skip FCM when GMS is missing.
- AppGallery review needs a working test account if sign-in is required.
- Website APK remains the fallback while review is pending.
