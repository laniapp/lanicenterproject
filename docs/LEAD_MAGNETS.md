# Lead magnets (Top 100 #5–10)

## Live URLs

| URL | Purpose | Keyword |
|-----|---------|---------|
| `/go` or `/links` | Bio link hub | — |
| `/l/wholesale` | Multi-supplier cart + MOQ | `جملة` / wholesale |
| `/l/pay` | COD vs wallets | `دفع` / pay |
| `/l/seller` | List-in-24h checklist | `تاجر` / seller |

Query params: `lang=ar|ckb|en`, `next=/shop`, `source=`, `utm_*`, `creator=` / `ref=`

Example:  
`https://lanicenter.com/l/wholesale?lang=ar&creator=CODE&next=/shop`

## APIs

| Method | Path | Notes |
|--------|------|--------|
| GET | `/api/storefront/lead-magnets/:slug` | Public copy (tip1 only) |
| POST | `/api/storefront/lead-magnets/:slug/capture` | Hash phone + send OTP (login or register) |
| POST | `/api/storefront/lead-magnets/:slug/unlock` | Verify OTP → session + full tips |
| GET | `/api/platform/lead-magnets/summary?days=7` | Admin counts |

Phone is stored as **SHA-256 hash only** (no raw phone in `lead_magnet_captures`).

## OTP + `?next=`

1. User enters Iraq phone → capture logs hash → OTP via Telegram/WhatsApp  
2. New phones → register mode (name + OTP → auto password account)  
3. Existing phones → login OTP  
4. Unlock returns JWT + locked tips; page redirects to `next` (default per magnet)  
5. Flutter: `?next=/checkout` saved via `PendingNavigation` and applied after auth sheet success  

## Files

- `server/public/site/lead-magnet.html` + `js/lead-magnets.js`
- `server/public/site/go.html`
- `server/src/modules/leadMagnetController.ts`
- `server/src/services/leadMagnetContent.ts`
- `lanicenter/lib/services/pending_navigation.dart`
