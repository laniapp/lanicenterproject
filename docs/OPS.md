# Lani Ops control plane

Platform operators use the Flutter app **`lanicenter_admin`** against `/api/platform/*`.

| Surface | Role |
|---------|------|
| **`lanicenter_admin` (Flutter)** | Canonical marketplace ops console |
| **`staff.*` / `admin.*` web** | Login + APK/desktop **downloads only** — not a browser ops panel |
| Supplier app | Seller / org staff (`SellerStaff`) |
| Buyer app | Customers (`Buyer`) |

Auth tables stay separate (`PlatformOperator` ≠ `SellerStaff` ≠ `Buyer`).

The retired web console JS under `server/public/staff/js/` is not product UI (see `staff-RETIRED.md`).

## Money loop

1. Checkout / payment capture → `OrderSettlement` (HELD)
2. Delivered or schedule → RELEASABLE → `POST /api/platform/settlements/:id/release`
3. Cron `*/15 * * * *` also promotes/releases due settlements (`startSettlementSchedule`)
4. Platform creates / marks `PayoutRequest` paid → wallet debit + `PlatformLedgerEntry`

Seller earnings APIs are **read-only**; sellers cannot create payouts.

## Key platform routes

| Area | Routes |
|------|--------|
| Orgs / fees | `PATCH /api/platform/organizations/:id` (fee + settlement fields) |
| Finance | `/api/platform/organizations/:id/finance`, `/finance/summary`, `/settlements*`, `/payouts*`, `/ledger` |
| Orders | `/api/platform/orders`, `…/:id`, `…/:id/action` |
| Buyers | `/api/platform/buyers`, `…/:id/active` |
| Onboarding | `POST /api/platform/supplier-applications/:id/provision` |
| Flags | `POST /api/platform/suppliers/:id/flags` |
| Queues / health | `/api/platform/queues`, `/api/platform/health-ops` |
| Settings / flags | `/api/platform/settings`, `/api/platform/marketplace/feature-flags` |
| MFA | `/api/platform/totp/setup|confirm|disable` |

## Suspend loop

Admin suspends seller → storefront product list/get hide inactive sellers → seller login blocked with suspended message.

## iOS builds (no local Mac)

See [`ios-build.md`](ios-build.md) — Codemagic / GitHub Actions unsigned IPAs for Sideloadly, optional TestFlight after Apple Developer enrollment.
