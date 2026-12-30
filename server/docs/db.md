# Lani Center database map

Living reference for PostgreSQL + Prisma (`server/prisma/schema/`).  
**Follow this for every schema, API, and settings change.**

Config: `package.json` → `"prisma": { "schema": "prisma/schema" }` with `prismaSchemaFolder`.

## Sides

The same code runs on two databases. They do not share rows.

| Side | Where | Database | How it starts |
|------|--------|----------|----------------|
| `public` | Homeserver | That machine's Postgres (`DATABASE_URL_PUBLIC`, or `DATABASE_URL` when it is not Supabase) | `NODE_ENV=production` forces this side |
| `work` | Mac, day-to-day and tests | Supabase (`DATABASE_URL_WORK`) | `npm run dev` |

A public process refuses a Supabase URL. A work process refuses anything else. `/api/health` reports `side`.

---

## 1. Actors and tenancy

Three separate identity worlds — never mix auth tables across them.

| Actor | Models | Host / product |
|-------|--------|----------------|
| **Buyer** | `Buyer`, tokens, addresses, cart, wishlist | Customer store / app |
| **Seller staff** | `SellerStaff`, passkeys, staff permissions | `supplier.*` panel + Flutter supplier |
| **Platform operator** | `PlatformOperator` | `staff.*` marketplace ops |

**Tenant root:** `Seller.id` (often called “org” in app code). Almost all commercial data scopes via `sellerId`.

```mermaid
flowchart TB
  subgraph actors [Actors]
    Buyer
    SellerStaff
    PlatformOperator
  end
  Seller["Seller tenant root"]
  Buyer --> CartItem
  Buyer --> Order
  SellerStaff --> Seller
  Seller --> Product
  Product --> ProductVariant
  Seller --> Order
  Order --> OrderLine
  OrderLine -.->|"variantId string"| ProductVariant
  Seller --> SettingKeys["Setting seller:id:key"]
  Seller --> Money["WalletLedger / Settlements / Payouts"]
  PlatformOperator -.-> Seller
```

### Operating rules

1. Tenant root is `Seller.id` (`sellerId`).
2. Settings: write `seller:{sellerId}:{shortKey}` only; read may fall back to legacy `org:` then global.
3. Money truth: `WalletLedgerEntry` + `OrderSettlement` (+ `PlatformLedgerEntry` / `PayoutRequest`). Legacy: `FinancialLedger` (no writes), settings `wallet*Balance` (mark-paid still syncs for one release).
4. Catalog: `Product` = SPU, `ProductVariant` = SKU; stock/price writes on variants when present.
5. Categories: platform taxonomy has `sellerId = null`; products attach to leaf (`isLeaf`) via `categoryId`.
6. No `deletedAt` — use `isActive`, `StaffStatus`, or seller suspend fields.
7. Prefer numbered migrations over silent `db push` for lasting changes.
8. **Data lane:** `Buyer` / `Seller` / `PlatformOperator` carry `dataLane` (`PUBLIC` | `TEST`). Guests and PUBLIC logins never see TEST actors/catalog; TEST logins never see PUBLIC. Products/orders inherit lane via seller/buyer. Platform categories (`sellerId = null`) are shared. Wipe+seed: `CONFIRM_WIPE=YES node scripts/publish-clean-db.mjs`.

---

## 2. Schema files

| File | Domain |
|------|--------|
| [`base.prisma`](../prisma/schema/base.prisma) | Generator + datasource |
| [`buyers.prisma`](../prisma/schema/buyers.prisma) | Buyers & buyer commerce side |
| [`staff.prisma`](../prisma/schema/staff.prisma) | Platform operators |
| [`seller-tenant.prisma`](../prisma/schema/seller-tenant.prisma) | Seller, staff RBAC, settings, API keys, OTP, audits |
| [`catalog.prisma`](../prisma/schema/catalog.prisma) | Products, variants, categories, colors, attributes |
| [`orders.prisma`](../prisma/schema/orders.prisma) | Orders, lines, order threads/messages |
| [`payments.prisma`](../prisma/schema/payments.prisma) | Ledgers, settlements, payouts |
| [`marketplace.prisma`](../prisma/schema/marketplace.prisma) | Inquiries, RFQ, deals, shipping, coupons, notifs |

---

## 3. Complete model inventory

### 3.1 Buyers — `buyers.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `Buyer` | `buyers` | self | Customer account (+ optional `avatarUrl`, `googleSub`, `mfaSecret` / `mfaEnabled` authenticator). `publicId` is a short code (one letter plus 4 characters), written once by a trigger and cannot be updated. |
| `BuyerDeviceToken` | `buyer_device_tokens` | `buyerId` → Buyer | FCM tokens |
| `BuyerAddress` | `buyer_addresses` | `buyerId` → Buyer | Checkout addresses (+ lat/lng) |
| `BuyerAiMemory` | `buyer_ai_memory` | `buyerId` → Buyer | Assistant budget, city, size, and brand notes |
| `BuyerRefreshToken` | `buyer_refresh_tokens` | `buyerId` → Buyer | Session rotation |
| `CartItem` | `cart_items` | `buyerId`; `productId`/`variantId` **no FK** | Cart line (SKU) |
| `WishlistItem` | `wishlist_items` | `buyerId`; `productId` **no FK** | Wishlist |
| `ProductReview` | `product_reviews` | `productId` → Product, `buyerId` → Buyer | Product rating |
| `SellerReview` | `seller_reviews` | `sellerId` → Seller, `buyerId` → Buyer | Store rating |

### 3.2 Platform staff — `staff.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `PlatformOperator` | `platform_operators` | none | Marketplace ops login |
| `PlatformOperatorDeviceToken` | `platform_operator_device_tokens` | `platformOperatorId` | Ops app FCM |
| `DeviceBan` | `device_bans` | none (platform) | SHA-256 of the OS device id or the app install id. `isActive` blocks buyer and supplier API calls. Raw ids and IMEI are not stored. |
| `SeenDevice` | `seen_devices` | `accountKind` + `accountId` (buyer or seller staff) | Last device key seen on an authenticated request. |
| `PlatformAuditLog` | `platform_audit_logs` | `actorId` → PlatformOperator | Ops audit |
| `SupportDeskInvite` | `support_desk_invites` | `createdByOperatorId` → PlatformOperator | Expiring `/go/:token` desk unlock links (store token SHA-256 only) |
| `AppInstallInvite` | `app_install_invites` | `createdByOperatorId` → PlatformOperator | Installer download invites |
| `AppRemoteConfig` | `app_remote_config` | none (platform) | Public API addresses the apps read on launch. Operators change them from OPS. |
| `OpsServiceEvent` | `ops_service_events` | none (platform) | Append-only OTP/AI/client/payment/KYC ops telemetry (masked phone; never OTP plaintext). Kinds include `otp.*`, `ai.unavailable`, `client.*`, `payment.webhook_fail`, `kyc.upload_fail`. |
| `OpsTicket` | `ops_tickets` | none (platform) | OPS inbox bugs/AI escalations (English title/summary) |

**Enums:** `PlatformRole` = `OWNER` \| `STAFF`; `OpsTicketSource` = `BUYER` \| `SUPPLIER` \| `SYSTEM` \| `OPERATOR`; `OpsTicketStatus` = `OPEN` \| `TRIAGED` \| `RESOLVED` \| `CLOSED`

### 3.3 Seller tenant / auth — `seller-tenant.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `Seller` | `sellers` | root | Vendor/business tenant. `publicId` is a short locked code. |
| `SellerStaff` | `seller_staff` | `sellerId?` → Seller | Panel users. `publicId` is a short locked code. `sellerId` is the store open right now. |
| `SellerStaffStore` | `seller_staff_stores` | staff + seller | One login can be owner, co-owner, or staff on more than one store. |
| `SellerDeviceToken` | `seller_device_tokens` | `sellerStaffId` | Staff FCM |
| `Passkey` | `passkeys` | `sellerStaffId` | WebAuthn |
| `SellerSecuritySession` | `seller_security_sessions` | `sellerStaffId` (+ optional `sellerId`) | Revocable panel/app sessions (hashed session + CSRF) |
| `SellerTrustedDevice` | `seller_trusted_devices` | `sellerStaffId` | New-device trust (hashed device id, 30d) |
| `SellerAuthChallenge` | `seller_auth_challenges` | optional `sellerStaffId` | MFA / device / passkey / TOTP one-time challenges (hashed) |
| `Permission` | `permissions` | `sellerId` | RBAC permission keys |
| `SellerStaffPermission` | `seller_staff_permissions` | staff ↔ permission | Direct grants |
| `SellerRole` | `seller_roles` | `sellerId` | Named roles (+ `fullAccess`) |
| `RolePermission` | `role_permissions` | role ↔ permission | Role grants |
| `ApiKey` | `api_keys` | `sellerId` | Integration keys |
| `Setting` | `settings` | **key string** (not FK) | Global + scoped KV |
| `PhoneOtp` | `phone_otps` | phone PK | OTP hashes only. Delivery: WhatsApp = Meta Cloud API; Telegram/SMS = OTPIQ (no OTPIQ WhatsApp). |
| `AuditLog` | `audit_logs` | `sellerStaffId` | Staff action log |
| `SecurityScan` | `security_scans` | `sellerId?` → Seller (`null` = platform) | Seller / platform security scans |

**Enums:** `BusinessType`, `Role`, `StaffStatus`, `SellerAuthChallengeKind`

**Seller lifecycle:** `isActive`, `suspendedAt` / `suspendedReason` / `suspendedByOperatorId`, fee/settlement policy fields on `Seller`.

**Seller KYC / verification:** `verificationStatus` (`DRAFT` \| `PENDING_REVIEW` \| `APPROVED` \| `REJECTED` \| `SUSPENDED`), `rejectionReason`, `verifiedAt`, `verifiedByOperatorId`, legal archive `archivedAt` / `archivedReason`. Product create/update requires `APPROVED` (and not suspended/archived). Models in [`seller-kyc.prisma`](../prisma/schema/seller-kyc.prisma): `SellerKycProfile`, `SellerKycDocument` (private `LANI_DATA_ROOT/kyc/…`). Operators load media via Bearer `GET /api/platform/kyc/sellers/:id/documents/:docId/file` (never open `api.*` in a browser tab). Legacy HMAC `/api/kyc-private/*` rejects document navigation. `SellerLegalAcceptance`, `SellerForensicEvent` (includes `KYC_DOC_UPLOAD` with `captureSource` / `clientQuality` / `ocrNationalIdHint` metadata). Camera required for `NATIONAL_ID_*`, `RESIDENCE_CARD_*`, `SELFIE_WITH_ID` (`cameraCapture` or `X-Kyc-Capture: camera`; gate helper `kycCaptureGate.ts`). Company docs may still use gallery. Platform `GET …/kyc/sellers/:id` returns stable `captureAssist` for admin mismatch badges. Migration `20261106163000_kyc_doc_upload_forensic` adds enum value; API boot also `ADD VALUE IF NOT EXISTS` so live hosts stay consistent if migrate deploy was blocked. Permission key for platform reviewers: `kyc.review` (OWNER implies all). Terms version constant: `v1.0-2026`.

**`businessType`:** `JWMLA_SELLER` (wholesale) | `DIVIDER` | legacy `MWFRED_SELLER` (retail). **New supplier signup/apply only allows JWMLA + DIVIDER.** Retail stores cannot join as suppliers; wholesalers/dividers still sell at retail prices to shoppers. Admin may convert existing types. KYC `accountType` (`INDIVIDUAL` \| `COMPANY`) is separate from `businessType`.

**Staff lifecycle:** `isActive`, `StaffStatus` (`ACTIVE` \| `TEMP_BANNED` \| `PERM_BANNED` \| `REMOVED`).

**Staff auth / lockout:** `failedLoginCount`, `failedLoginWindowAt`, `lockoutUntil`, `mfaRequiredAfter` (7-day grace after first login without MFA/passkey). Sessions idle **90 days** of inactivity / absolute **365 days**; JWT + cookies match 90d; buyer refresh tokens 90d (access JWT 7d). Trusted devices 30d. Never store raw session ids, device ids, or OTP codes — only SHA-256 hashes.

### 3.4 Catalog — `catalog.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `Product` | `products` | `sellerId?` → Seller | SPU (+ `archivedAt` / `archivedReason` legal hold; delete soft-archives) |
| `SellerKycProfile` | `seller_kyc_profiles` | `sellerId` → Seller | Onboarding typed fields |
| `SellerKycDocument` | `seller_kyc_documents` | `sellerId` → Seller | Immutable ID/docs evidence |
| `SellerLegalAcceptance` | `seller_legal_acceptances` | `sellerId` → Seller | Terms checkbox forensic |
| `SellerForensicEvent` | `seller_forensic_events` | `sellerId` → Seller | Court/police action log |
| `ProductVariant` | `product_variants` | via `productId` | SKU (stock, prices IQD) |
| `ProductColor` | `product_colors` | global | Shared color catalog |
| `Category` | `categories` | `sellerId?` null = platform | Tree taxonomy |
| `CategoryClosure` | `category_closure` | ancestor/descendant | O(1) subtree |
| `CategoryAttribute` | `category_attributes` | leaf category | Dynamic attrs |
| `ProductAttributeValue` | `product_attribute_values` | product × attribute | Attr values JSON |

**JSON / dual fields on Product:** `colorOptions`, `attributeOptions`, `priceTiers`, `keyAttributes`, `customization`, `images`; legacy string `category` + preferred `categoryId`.

**Dropship on Product:** `fulfillmentMode` (`STOCK`|`DROPSHIP`), `sourceStore` (`AMAZON`|`EBAY`|`ALIEXPRESS`|`OTHER`), `sourceUrl`, `sourceExternalId`, `sourceCurrency`, `sourceCostIqd` (private), `dropshipStatus`. **Only platform operators** create/edit DROPSHIP products (`/api/platform/dropship/*`). Seller `/api/products` cannot set dropship fields. Buyer APIs expose mode + store badge only (never cost).

**Inventory mode on Product:** `trackInventory` (default `true`). Mode A (`true`) = numeric qty on variants (`stock` / `stockReserved`); Mode B (`false`) = status toggle only (`isAvailable`) — buyer `inStock` ignores qty; cart/checkout/reserve skip qty caps (same sellable rule as DROPSHIP).

**Admin explore / AI add:** `POST /api/platform/dropship/explore` (local OpenAI-compatible Gemini at `GEMINI_BASE_URL`), `POST /api/platform/dropship/import-ai`, `POST /api/platform/dropship/add-from-url` (scrape → Gemini en/ckb/ar → create). Defaults: `http://localhost:1337/v1`, model `gemini-pro`, key `g4f`. Disable with `GEMINI_ENABLED=0`.

**Catalog translation:** `localizeProductCopy` prefers **local Gemini proxy** when `GEMINI_ENABLED` is on (supplier form translate + product save + dropship). Falls back to free Google Translate gtx. Search remains local-only (no Gemini on shopper search).

**`DropshipFulfillment`** (`orders.prisma` / `dropship_fulfillments`): auto-buy jobs after `markOrderPaid` (online) or COD create — processed immediately + cron every 2 min. Amazon/eBay adapters when env credentials are set. Admin app **Dropshipping** screen manages explore/catalog/jobs.

### 3.5 Orders — `orders.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `Order` | `orders` | `sellerId?`; `buyerId` **no Buyer FK** | Order header + payment fields |
| `OrderLine` | `order_lines` | via `orderId`; `variantId` **no FK** | Line snapshot |
| `OrderThread` | `order_threads` | `orderId` unique, `sellerId` | Order-scoped messaging |
| `OrderMessage` | `order_messages` | via `threadId` | Messages |

**Enum:** `OrderStatus` = `PENDING` \| `AWAITING_PAYMENT` \| `PROCESSING` \| `DISPATCHED` \| `DELIVERED` \| `RETURNED` \| `FAILED`

**Enum:** `PaymentStatus` = `NOT_REQUIRED` \| `PENDING` \| `PROCESSING` \| `PAID` \| `FAILED` \| `CANCELLED` \| `EXPIRED` \| `EXCEPTION`

**Payment fields on Order:** `paymentMethod` (string), `paymentStatus` (`PaymentStatus`), `externalPaymentId`, `paymentMeta` JSON.

### 3.6 Payments — `payments.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `WalletLedgerEntry` | `wallet_ledger_entries` | `sellerId` → Seller | Seller wallet. Prefer for seller movement |
| `BuyerWalletLedgerEntry` | `buyer_wallet_ledger_entries` | `buyerId` → Buyer | Buyer wallet. Top-up credits only after the provider reports PAID |
| `WalletTopup` | `wallet_topups` | buyer or seller id | Pending online top-up. Not a balance |
| `OrderSettlement` | `order_settlements` | `orderId` unique, `sellerId` | Escrow per order |
| `PlatformLedgerEntry` | `platform_ledger_entries` | optional `sellerId` | Platform books |
| `PayoutRequest` | `payout_requests` | `sellerId` | Seller payouts |
| `FinancialLedger` | `financial_ledgers` | **none / global** | **LEGACY — do not use for new money** |

**Settlement status (string):** `HELD` \| `RELEASABLE` \| `RELEASED` \| `REFUNDED` \| `CANCELLED`  
**Payout status (string):** `PENDING` \| `PROCESSING` \| `PAID` \| `FAILED` \| `REJECTED`

### 3.7 Marketplace — `marketplace.prisma`

| Model | Table | Ownership | Purpose |
|-------|-------|-----------|---------|
| `Inquiry` | `inquiries` | `sellerId` | Buyer→seller ticket (no chat) |
| `Rfq` | `rfqs` | optional `buyerId` string | Request for quote |
| `RfqQuote` | `rfq_quotes` | `sellerId` | Seller quote on RFQ |
| `SavedSeller` | `saved_sellers` | buyer + seller | Follow store |
| `ProductQuestion` | `product_questions` | product + seller | Q&A |
| `DealCampaign` | `deal_campaigns` | `sellerId?` null = platform | Deals/banners (+ `slot`, `priority`, `paidUntil`, `priceIqd`) |
| `ListingPromotion` | `listing_promotions` | `sellerId` | Paid placements (sponsored, bump, hero, deals, video, city) |
| `SellerMonetizationPurchase` | `seller_monetization_purchases` | `sellerId` | Promo/badge purchase lifecycle (`WALLET` \| online; PENDING→PAID) |
| `ShippingZone` | `shipping_zones` | `sellerId` | COD/fee/ETA by region |
| `Coupon` | `coupons` | `sellerId?` null = platform | Discounts (`fundedBy` SELLER\|PLATFORM) |
| `LoyaltyAccount` | `loyalty_accounts` | `buyerId` unique **no Buyer FK** | Points/tier |
| `BuyerMembership` | `buyer_memberships` | `buyerId` → Buyer | Market Plus (free ship + early deals) |
| `MarketplaceFeatureFlag` | `marketplace_feature_flags` | global key PK | Feature flags |
| `SellerNotification` | `seller_notifications` | `sellerId` **no FK** | In-app inbox |
| `ProductInsightEvent` | `product_insight_events` | `sellerId` → Seller; `productId` → Product | Analytics events |

---

## 4. Settings key registry

Canonical write form: **`seller:{sellerId}:{shortKey}`**  
Legacy read fallback: `org:{sellerId}:{shortKey}` then unscoped `{shortKey}`.

Source of truth in code: `TENANT_SETTING_KEYS` in [`adminController.ts`](../src/modules/adminController.ts).

### Tenant-writable short keys

| Group | Keys |
|-------|------|
| Brand / public | `companyName`, `companyNameCkb`, `companyNameAr`, `companyLogo`, `publicBioEn`, `publicBioCkb`, `publicBioAr`, `publicCity`, `publicCover`, `publicWebsite`, `publicCapabilities`, `publicCertifications`, `publicStaffBand`, `publicFacilityM2`, `publicYears` |
| Supplier KYC images (legacy) | `idCardFront`, `idCardBack` — migrated into private `SellerKycDocument` via `kycMigrateSettings`. Prefer KYC docs + admin Bearer viewer; do not build new UI on settings keys. |
| Store ops | `sysStorePaused`, `sysSupportPhone`, `sysSupportWhatsapp`, `storeBranches` |
| Appearance | `sysLang`, `sysTheme`, `sysFontEn`, `sysFontAr`, `sysFontCkb`, `sysFontSize` |
| FX | `sysExchangeCity`, `sysExchangeCurrency`, `pricesCanonicalIqd` |
| Product IDs | Always `ProductVariant.sku` = `LC-` + 8 hex. Server-allocated; **not seller-editable**. Legacy settings `productIdPrefix` / `productIdNext` ignored. |
| Ledger UI toggles | `showFibLedger`, `showFastPayLedger`, `showZainLedger`, `showQiLedger` |
| Wallet (legacy / restricted) | `walletFib*`, `walletFastPay*`, `walletZain*`, `walletQi*`, `walletAsiaPay*` (connected, accountId, apiKey, balance) — **balances/credentials stripped on seller POST** |
| Security UI | `securityAuditScheduleEnabled`, `securityAuditTargetUrl` |
| Auth flag | `sys2FA` — **must not be toggled via settings POST alone** |

### Platform-only / non-tenant-writable

- `publicVerified`, `publicTopRated`, `publicFastShip` (trust badges — platform sets; sellers may purchase via promote APIs)
- `posEnabled` — ops gate for Lani POS access (`seller:{id}:posEnabled`); sellers cannot self-enable; see `src/services/posEntitlement.ts`
- Metadata keys like `seller:{id}:folder:{type}` (filtered from settings UI)
- Global platform schedule keys as used by security audit
- Monetization catalog (global `Setting` keys):
  - `platform:freeShippingThresholdIqd`
  - `platform:marketPlusPriceIqd`, `platform:marketPlusDays`, `platform:marketPlusPlans`
  - `platform:verifiedBadgePriceIqd`, `platform:fastBadgePriceIqd`
  - `platform:bumpPriceIqd`, `platform:heroSlotPriceIqd`, `platform:dealsSlotPriceIqd`
  - `platform:sponsoredFeedPriceIqd`, `platform:sponsoredSearchPriceIqd`, `platform:categoryPinPriceIqd`
  - `platform:videoFeedPriceIqd`, `platform:cityBoostPriceIqd`
  - `platform:badgeDays` — verified/fast badge duration when purchased/renewed (default 365)
  - `platform:heroSlotMax` — concurrent active hero banners
  - `platform:otpDailyLimitIp` / `Phone` / `Device` — OTP & VerifySpeed starts per Baghdad day
  - `platform:bnplPartnerFeePercent`, `platform:bnplDefaultMonths`, `platform:bnplEnabled`

### Paid SKU → entitlement → limit

| Who | SKU | Grant | Hard limit |
|-----|-----|-------|------------|
| Buyer | Market Plus | `BuyerMembership` plan `PLUS` | One active; renew extends `endsAt` |
| Seller | Listing promotions | `ListingPromotion` until `endsAt` | No second active same `kind`+product; hero capped by `heroSlotMax` |
| Seller | Badges | Settings `publicVerified` / `publicFastShip` (+ `*Until`) | One each; repurchase extends `*Until` |
| Anyone | OTP / VerifySpeed start | — | Daily caps by IP + phone + device (`DailyAbuseCounter`) |

### VerifySpeed / abuse tables

| Model | Table | Purpose |
|-------|-------|---------|
| `VerifySpeedPending` | `verifyspeed_pending` | Persist deeplink `verificationKey` → expected phone (survives restart) |
| `DailyAbuseCounter` | `daily_abuse_counters` | Baghdad-day counts for `otp_start` keyed by `ip` / `phone` / `device` |

Paid ads/badges/bumps debit seller `WalletLedgerEntry` (`direction=debit`, `provider=lani_ads`) and post `PlatformLedgerEntry` (`entryType=FEE_RETAINED`, `accountType=PLATFORM_REVENUE`, memo in `meta`). Do not credit `FinancialLedger`.

Market Plus activates `BuyerMembership` (plan `PLUS`); checkout waives shipping while active.

---

## 5. Money layering

| Layer | Use |
|-------|-----|
| **Current** | `OrderSettlement` (escrow), `PlatformLedgerEntry`, `WalletLedgerEntry`, `PayoutRequest`; fee snapshot on `Seller.platformFeePercent` |
| **Platform APIs** | `/api/platform/organizations/:id/finance`, `/settlements`, `/payouts`, `/ledger` — Staff settles suppliers (sellers cannot create payouts) |
| **Cron** | `startSettlementSchedule` every 15m on server boot |
| **Legacy A** | `FinancialLedger` global FIB/FastPay/Zain/Qi columns — **deprecated; no writes** |
| **Legacy B** | Settings `wallet*Balance` — historical; dashboard zeros wallets for marketplace hold model |

When adding money logic: post `WalletLedgerEntry` / settlement / platform ledger rows; do **not** write `FinancialLedger`.

**Transition (order mark-paid):** `markPaid.creditLedger` writes a `WalletLedgerEntry` (`direction=credit`, `provider` = payment method) **and** still increments settings `wallet*Balance` for one release so any leftover settings readers stay consistent. Prefer summing `WalletLedgerEntry` for new reads; remove the settings sync once all UIs/APIs use the ledger.

### Platform control plane (ops)

Cross-tenant supervision lives under `/api/platform/*` (`PlatformOperator` JWT). See [`docs/OPS.md`](../../docs/OPS.md). Do not reuse seller `adminAuthorize` for marketplace Staff actions.

---

## 6. Soft delete & status conventions

| Pattern | Where |
|---------|--------|
| `isActive` | Buyer, Seller, SellerStaff, Product, ProductVariant, Coupon, DealCampaign, ProductColor, PlatformOperator |
| `StaffStatus` | SellerStaff bans/removal |
| Seller suspend | `suspendedAt`, `suspendedReason`, `suspendedByOperatorId` |
| Order lifecycle | `OrderStatus` enum |
| Payment lifecycle | Order.`paymentStatus` → `PaymentStatus` enum |
| Other string statuses | inquiries, RFQ, Q&A (settlements/payouts use enums) |

**There is no `deletedAt` column anywhere.**

---

## 7. Ownership quick reference

| Entity | Required tenant key | Notes |
|--------|---------------------|-------|
| Product / Coupon / ShippingZone / Permission / Role / ApiKey | `sellerId` (product optional in schema — treat as required in app) | |
| ProductVariant | via Product | No direct `sellerId` |
| Order / OrderLine | Order.`sellerId` | Lines snapshot SKU |
| CartItem | Buyer + `variantId` | No Prisma product FK |
| Category | `sellerId` null = platform | Prefer platform taxonomy |
| Setting | key prefix | Not a relation |
| Settlements / notifs / insights / scans | `sellerId` (+ insight `productId` → Product; scan nullable for platform) | FKs in place |

---

## 8. Schema vs migrations drift

Catch-up migration `20260804223000_graph_hardening_fks_enums` now creates (IF NOT EXISTS) and hardens:

- `WalletLedgerEntry`, `OrderSettlement`, `PlatformLedgerEntry`, `PayoutRequest`
- `SellerNotification`, `OrderThread`, `OrderMessage`, `ProductInsightEvent`
- Seller fee/settlement columns were already on live `sellers` (from earlier push)

**Greenfield fix (2026-08-30):** `prisma migrate deploy` on an empty DB applies cleanly through `20260830240000_app_install_invites`. Earlier holes patched in-place:

- Baseline includes `buyer_addresses` + `order_lines`
- `20260730230000_order_address_coords` creates `buyer_addresses` if missing
- `20260801040000_product_price_tiers` jsonb_agg alias fix
- `20260802020000_cart_order_variant_id` creates `order_lines` if missing
- `20260814220000_monetization_promotions_membership` creates `coupons` if missing
- `20260830233000_schema_push_catchup` closes residual push-era drift vs Prisma schema

**Existing push-era DBs** (local `lanicenter` that never recorded migrations): do **not** re-run baseline CREATE; use `prisma migrate resolve --applied <name>` for each applied-by-push migration, or rebuild from empty.

**Rule:** when touching schema further, add a real migration so clone/rebuild matches.

Follow-up `20260821180000_harden_insight_scan_payment`: insight→product FK, scan→seller FK (nullable), `PaymentStatus` enum.

---

## 9. Hardening backlog (touch-as-you-go)

Done in `20260804223000_graph_hardening_fks_enums`:

- [x] Catch-up `CREATE TABLE IF NOT EXISTS` for wallet/settlement/payout/notif/thread/insight tables
- [x] FK: `Order.buyerId` → `Buyer`
- [x] FK: `CartItem` / `WishlistItem` → `Product` (+ cart `variantId` → `ProductVariant`)
- [x] FK: `OrderLine` → `Product` / optional `ProductVariant`
- [x] FK: settlement / payout / wallet / notification / insight / thread `sellerId` → `Seller`
- [x] Enums: `OrderSettlementStatus`, `PayoutRequestStatus`

Done in `20260821180000_harden_insight_scan_payment`:

- [x] FK: `ProductInsightEvent.productId` → `Product` (orphans deleted; `ON DELETE CASCADE`)
- [x] FK: `SecurityScan.sellerId` → `Seller` (nullable; `__platform__` → `NULL`; `ON DELETE CASCADE`)
- [x] Enum `PaymentStatus` on `Order.paymentStatus`
- [x] New payment credits write `WalletLedgerEntry` (+ keep settings `wallet*Balance` sync for one release). `FinancialLedger` remains unused (no writes). Model kept until a later drop migration.

Still open:

- [ ] Drop settings `wallet*Balance` sync from `markPaid` once all readers use `WalletLedgerEntry` sums
- [ ] Optionally drop legacy `FinancialLedger` table after confirming no tooling depends on it

---

## 10. Local translate + search (no AI API keys)

See **[`ai-local.md`](./ai-local.md)**. Free Google Translate is for **product copy only**. Search uses lexicon + Latin romanization only (never network translate; unknown slang → empty).

Update this checklist when items land.
