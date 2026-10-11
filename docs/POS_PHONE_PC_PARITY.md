# Lani POS — Phone ↔ Windows parity contract

This is the product contract for `packages/lani_pos` + `lanicenter_pos`.

## Source of truth

| Data | Source of truth | Notes |
|------|-----------------|--------|
| Products, categories, prices, barcodes, photos | **Live cloud sync** when enabled; else **Drive Bridge** zip | Keep sync ON on every till that sells |
| Sales, returns, stock movements | **Live cloud sync** | Do not rely on Drive Bridge for sales |
| Open cart / unfinished sale | Device-local | Expected |
| Sticker printer selection | Device-local (Windows) | Hardware |
| Cash drawer session | Device-local | Expected |

**Rule:** Prefer live cloud sync for multi-device shops. Drive Bridge is for phone↔PC catalog/photo handoff and emergency backup — not a second sales ledger.

### Live sync ↔ Drive conflict rules

1. **Enabling live sync** always shows a confirmation (sync becomes SoT). Copy is stronger when Drive is already signed in; Drive stays for catalog/photo handoff only.
2. **Publish / safe import / counts import** while live sync is ON ask for confirmation (catalog handoff only — not a sales ledger).
3. **Emergency full Drive restore** is blocked until live sync is turned OFF.
4. **Local file restore** (`BackupHelper.restoreBackup`) is blocked while live sync is ON (same rule as Drive emergency restore).
5. Phone publishes `Lani_POS_Bridge_phone.zip`; PC publishes `Lani_POS_Bridge_pc.zip`. Import prefers the peer zip.

## Feature matrix

| Feature | Phone | Windows | Notes |
|---------|-------|---------|-------|
| Login / roles | ✓ | ✓ | Same |
| Dashboard | ✓ | ✓ | Same |
| Products CRUD | ✓ | ✓ | Camera capture phone-only; gallery both |
| Categories | ✓ | ✓ | Same |
| Cashier | ✓ | ✓ | Optional “data entry mode” hides Cashier on either device |
| Customers / debt | ✓ | ✓ | Same |
| Inventory | ✓ | ✓ | Same |
| Reports / PDF | ✓ | ✓ | Same |
| Barcodes | ✓ PDF | ✓ PDF + stickers | PDF on both; stickers = desktop printers |
| Price labels | ✓ PDF | ✓ PDF + stickers | Same |
| Drive Bridge | ✓ | ✓ | `Lani_POS_Bridge_phone.zip` ↔ `…_pc.zip` (DB + product photos + brand logo) |
| Live cloud sync | ✓ | ✓ | Register as Phone or PC by OS class |
| Device security | ✓ | ✓ | Needs cloud sync |
| Server Manager | — | — (Linux ✓) | `systemctl` host control; not on Windows POS |
| Window fullscreen | — | ✓ | Desktop chrome |

## Intentional hardware gaps (not bugs)

1. **Camera** — phone only.
2. **TSPL / Win32 sticker printers** — Windows/desktop only; phone uses PDF.
3. **Server Manager** — Linux desktop only (`systemctl`); hidden on Windows POS and phone.

## Device modes

- **Data entry mode** (optional on phone *and* PC): hides Cashier; use for catalog/counts/reports.
- **Till mode** (default on Windows): Cashier visible.
- Either device can switch modes in Settings → Appearance.

## Packaging

Windows POS installer is defined in `packaging/apps.json` as app id `pos` (`lanicenter_pos`).

## Deep plan (phone ↔ Windows perfect parity)

### Phase A — Contract & gates (done in code)
1. Document SoT: live sync for sales; Drive for catalog/photo handoff.
2. Centralize capabilities in `PosPlatform` (camera, stickers, Linux Server Manager, window chrome, device name).
3. Data-entry mode on both phone and Windows; till mode default on desktop.
4. Conflict UX: confirm live sync + Drive overlap; block Drive emergency restore and local file restore while sync ON.

### Phase B — Shared product features (verify on both hosts)
1. Login, roles, dashboard, products, categories, customers, debt, inventory, reports.
2. Cashier on both when data-entry mode is off.
3. Barcode / price labels: PDF on both; sticker printers desktop-only.
4. Product photos: gallery both; camera capture phone-only.
5. Device Security when cloud sync is enabled.

### Phase C — Sync paths
1. **Preferred:** live JWT sync on every till that sells (same API URL, auto login).
2. **Bridge:** phone publishes `Lani_POS_Bridge_phone.zip` → PC Import (safe merge); reverse for catalog push to phone.
3. Never use Drive merge to reconcile concurrent sales — that is live sync’s job.
4. Heartbeat device names: `Lani POS Phone` / `Lani POS PC`.

### Phase D — Packaging & release
1. Android APK/AAB from `lanicenter_pos` / `packages/lani_pos`.
2. Windows installer via `packaging/apps.json` app id `pos` (build on Windows host).
3. Same version number on phone and PC for Device Security update pushes:
   `lanicenter_pos/pubspec.yaml`, `packages/lani_pos/pubspec.yaml`, and
   `AppConstants.appVersion` must match (semver before `+build`).

### Phase E — Acceptance QA (required before goal complete)

Status: **Proven** / **Partial** / **Blocked** / **Needs-user-device** / **N/A**. Agent Linux column is evidence only — not DoD.

| # | Scenario | Phone | Windows | Agent Linux | Pass? |
|---|----------|-------|---------|-------------|-------|
| 1 | Login + role menu | Partial (AuthScreen phone-shell; physical ANR) | Needs-user-device | Proven | NO |
| 2 | Add product + photo (gallery) | Needs-user-device | Needs-user-device | Partial | NO |
| 3 | Camera photo | Needs-user-device | N/A | N/A | NO |
| 4 | Data-entry mode hides Cashier | Partial (widget shell; physical ANR) | Needs-user-device | Proven | NO |
| 5 | Till mode shows Cashier + complete sale | Partial (Cashier + cash sale shell; physical ANR) | Needs-user-device | Proven | NO |
| 6 | Live sync sale appears on peer | Partial (enable-dialog shell; peer UI pending) | Needs-user-device | Partial (HTTP dual-client) | NO |
| 7 | Drive Publish → peer Import (sales kept) | Needs-user-device | Needs-user-device | Partial (offline merge) | NO |
| 8 | Live sync ON → Bridge publish warns | Partial (Settings publish shell; real Drive OAuth pending) | Needs-user-device | Partial (fake Drive widget) | NO |
| 9 | Emergency restore blocked while sync ON | Partial (Settings restore-block shell; physical pending) | Needs-user-device | Proven | NO |
| 10 | PDF barcode/label | Partial (PDF button shell; generate/share pending) | Needs-user-device | Proven | NO |
| 11 | Sticker printer | N/A | Needs-user-device | N/A | NO |
| 12 | Server Manager visible only on Linux | Proven (hidden; phone host-class shell) | Proven (hidden; windows host-class shell) | Proven | Partial* |

\*E12 intentional host gating is Proven in code/UI; phone+Windows “hidden” is expected, not a full DoD pass alone.

Agent evidence log (not DoD): `docs/PHASE_E_SMOKE_EVIDENCE.md` / `/opt/cursor/artifacts/PHASE_E_SMOKE_EVIDENCE.md`. **Parity / DoD still incomplete.**

### Physical QA handoff (remaining DoD rows)

**Parity / DoD still incomplete.** Code paths for Phase E are in place; mark Pass only after real devices.

| Item | Value |
|------|--------|
| Debug APK | `lanicenter_pos/build/app/outputs/flutter-apk/app-debug.apk` (also mirrored notes under `/opt/cursor/artifacts/lanicenter-pos-debug.apk.txt`) |
| Debug APK (CI) | Actions → **POS Android** (`.github/workflows/pos-android.yml`) → artifact **`lanicenter-pos-android-debug`**. Release APK not in CI (keystore). See `packaging/README.md` → CI (POS Android). |
| Package / app id | `com.lanicenter.pos` / `lanicenter_pos` |
| Cloud API | `https://api.lanicenter.com/api/pos` |
| Local Nest (agent/dev) | `http://127.0.0.1:3002` (or `:3000` if free) — seed `admin1` / `admin1` |
| Local SQLite login | `admin` / `Lonaxan21` (seeded when DB empty) |
| Cloud POS login | Use a real Nest user on prod (not the empty-DB SQLite seed). Local API tests use `admin1`/`admin1`. |
| Windows build | `packaging/apps.json` app id `pos` → Setup.exe on a **Windows** host (`server/public/pos/releases`) |
| Windows build (CI) | Actions → **POS Windows** (`.github/workflows/pos-windows.yml`) → artifacts **`lanicenter-pos-windows-bundle`** (+ **`lanicenter-pos-windows-setup`** when Inno succeeds). |

**Phone checklist** (physical Android — emulator ANR is not DoD):

1. Install debug APK → login (`admin`/`Lonaxan21` offline, or cloud user with live sync URL above).
2. E1 role menu · E2 gallery product photo · E3 camera · E4 data-entry hides Cashier · E5 till sale.
3. E6 live sync sale visible on peer (second device or PC).
4. E7/E8 Drive Bridge publish/import + live-sync warn (same Google account).
5. E9 restore blocked while sync ON · E10 PDF barcode/label · E12 Server Manager hidden.

**Windows checklist:**

1. Install Setup.exe from packaging publish dir (build on Windows).
2. Same E1/E2/E4/E5/E6/E7/E8/E9/E10 as phone (camera N/A).
3. E11 sticker printer · E12 Server Manager hidden.

**Drive Bridge detail (E7/E8):** same Google account; Publish phone → Import PC (sales kept) → reverse; with live sync ON, Publish/Import must warn. Automated proofs (not DoD): `test/e7_drive_bridge_merge_test.dart`, `test/e8_live_sync_drive_warn_test.dart`.

### Definition of done
- All Phase E rows pass on a real Android device and a Windows PC.
- Automated parity tests green (`packages/lani_pos/test/*parity*.dart`, `phase_e_contract_test.dart`).
- Installers ship the same feature set except intentional hardware gaps.

### Desktop smoke (not a substitute for Windows QA)
`lanicenter_pos` includes a Linux desktop runner so CI/agents can compile and
launch the shared Flutter shell. Linux proves desktop boot + SQLite + UI path;
it does **not** replace Windows sticker-printer or Setup.exe verification.

### Android debug APK (agent / CI)
`flutter build apk --debug` must succeed without `android/key.properties`.
Release tasks still require a real keystore (`key.properties`).
Debug APK proves the phone shell compiles; install on a device is still required
for Phase E acceptance.

CI: [`.github/workflows/pos-android.yml`](../.github/workflows/pos-android.yml) (`workflow_dispatch`) uploads **`lanicenter-pos-android-debug`**. Release APK is intentionally skipped in CI (no keystore). Trigger: `gh workflow run pos-android.yml --ref <branch>` after `gh auth login`, or Actions UI → **POS Android**.

## Next goal (queued — do not start yet)

**Status: QUEUED.** Do **not** implement sync engines, API bridges, or bridge schema migrations until phone↔Windows parity DoD is complete (Phase E + physical Android + Windows QA + main-API redeploy). This section is **Phase 1 planning only**.

**Lani POS ↔ supplier / marketplace catalog link** — begin **only after** this phone↔Windows parity goal is complete and verified. Do not interrupt parity work. **No integration code in this PR.**

**Contract stub (data only, not runtime-wired):** [`docs/POS_SUPPLIER_CATALOG_MAPPING.stub.json`](POS_SUPPLIER_CATALOG_MAPPING.stub.json) — Prisma↔POS field mapping, link keys, and SoT rules from the Phase 1 inventory below. Do not import from app/server code while QUEUED.

**Objective:** Keep `packages/lani_pos` / `lanicenter_pos` product identity consistent with the Lani supplier marketplace catalog (Prisma) without merging databases. Perfect related contracts first; add sync later.

**High-level phases (all deferred except planning):**

| Phase | Scope | Status |
|-------|--------|--------|
| **1** | Inventory entities/fields + SoT + link keys + non-goals (this section) | **Planning deepened** — still not implementation |
| **2** | Schema alignment on POS side only (optional link columns / mapping table) — **no Prisma merge** | Queued |
| **3** | Sync/bridge: supplier catalog APIs ↔ POS Nest sync (`/api/pos`) | Queued |
| **4** | Conflict rules, QA matrix, rollout | Queued |

---

### Phase 1 — Deferred inventory & contract (planning only)

Sources (read-only inventory):

| System | Location | Role |
|--------|----------|------|
| Marketplace catalog (Prisma) | `server/prisma/schema/catalog.prisma` | SPU `Product`, SKU `ProductVariant`, platform `Category` tree |
| Marketplace seller | `server/prisma/schema/seller-tenant.prisma` → `Seller` | Vendor tenant (`sellerId` on products) |
| POS Nest (Postgres sync hub) | `server/pos-api/db/migrations/001_baseline.sql` | `products`, `categories`, `suppliers`, stock_* |
| POS Flutter (SQLite till) | `packages/lani_pos/lib/models/{product,category,supplier}.dart` | Device-local models mirrored via live sync |

#### 1a. Entity inventory — marketplace Prisma

**`Product` (SPU)** — `@@map("products")`

| Field | Type / notes | Bridge relevance |
|-------|----------------|------------------|
| `id` | UUID PK | External identity; do **not** reuse as POS `products.id` |
| `nameEn` / `nameCkb` / `nameAr` | Localized titles | POS has single `name` |
| `category` / `categoryId` | Legacy string + leaf FK → `Category` | Map leaf only |
| `brand` | String | **Gap** on POS product row |
| `summary`, `size` | Optional | Map to POS `summary` / `size` |
| `attributeOptions`, `colorOptions`, `colors` | Variant axes JSON | POS is flat SKU/till row |
| `priceTiers`, `wholesaleMoq`, `dividerMoq` | MOQ tier list | → POS price columns (policy TBD) |
| `listPrice` / `salePrice` | IQD decimals | Fallback when no variant |
| `costPrice` / `sourceCostIqd` | Seller/analytics cost | Not buyer-facing; ≠ POS WAC |
| `image` / `images` / `videoUrl` | CDN/upload paths | POS local photo store |
| `barcode` | Optional SPU GTIN | Use if no SKU barcode |
| `isAvailable`, `condition`, `fulfillmentMode`, `dropshipStatus` | Listing state | ≠ till on-hand stock |
| `sellerId` | FK → `Seller` | Marketplace vendor — **not** POS `suppliers.id` |
| `variants` | `ProductVariant[]` | Prefer SKU grain for POS rows |

**`ProductVariant` (SKU)** — `@@map("product_variants")`

| Field | Type / notes | Bridge relevance |
|-------|----------------|------------------|
| `id` | UUID PK | Stable SKU identity for link table |
| `productId` | FK → Product | Parent SPU |
| `sku` | **Unique** string | Primary natural key candidate |
| `attributes` | JSON axes (Color/Size…) | Encode into POS `name`/`size` or notes |
| `titleEn`/`titleCkb`/`titleAr` | Optional; else inherit Product | Locale pick for POS `name` |
| `retailPrice` / `wholesalePrice` / `dividerPrice` / `priceTiers` | IQD | → `price` / `wholesale_price` / `wholesaler_price` |
| `stock` / `stockReserved` | Marketplace listing qty | **Not** POS warehouse SoT |
| `imageUrl` | Optional SKU image | Prefer over SPU image when set |
| `isAvailable` | Boolean | Soft-hide vs delete policy TBD |
| _(no `barcode` column today)_ | Comment on Product says “SKU barcodes live on variants” but schema has **no** variant barcode field yet | Gap: treat `sku` as scan key **or** add variant barcode in a later marketplace schema change (separate from POS bridge) |

**`Category` (platform taxonomy)** — tree + closure; products attach to **leaf** (`isLeaf`). Multilingual names + `slug`. Optional legacy `sellerId` (migrating to platform-owned).

**`Seller`** — `id`, unique `name`, `phone`, settlement/fee fields. Marketplace vendor identity.

#### 1b. Entity inventory — POS Nest / Flutter

**`products`** (Nest baseline + Flutter `Product`)

| Column / field | Notes |
|----------------|--------|
| `id` | Local UUID / device id — independent of marketplace |
| `barcode` | Unique when set (partial unique index); primary till scan key |
| `name` | Single locale string |
| `category_id` / `category_name` | Local category row (not marketplace slug) |
| `summary`, `size` | Optional |
| `stock` | Aggregated from `stock_balances` / movements on Nest |
| `current_wac` | Weighted average cost — till accounting |
| `price`, `wholesale_price`, `wholesaler_price` | Flat retail/wholesale |
| `image_path` / `images_json` | Local filenames |
| `units_per_pack`, `low_stock_threshold`, reorder_* | Till ops |
| `device_id`, `row_version`, `updated_at`, `deleted_at` | Sync metadata |

**`categories`** — flat local list (`name`, icon, color, `order_index`); not a 4-level taxonomy.

**`suppliers`** — local contact (`name`, `phone`, `address`, `email`, `notes`). Used for purchases/returns — **not** a marketplace `Seller` row.

**Stock domain (POS-owned):** `stock_balances`, `stock_movements`, `stock_lots`, `stock_reservations`, `stock_transfers`, `stock_adjustments`, `stock_counts`, plus purchase/sale/return invoices. None of these exist in marketplace Prisma as warehouse SoT.

#### 1c. Field mapping matrix (contract draft)

| Marketplace | POS | Mapping notes |
|-------------|-----|---------------|
| `Product.id` | _(link column / map table)_ | Store as `marketplace_product_id`; never overwrite POS PK |
| `ProductVariant.id` | _(link column / map table)_ | Store as `marketplace_variant_id` — preferred link grain |
| `ProductVariant.sku` | `barcode` **or** dedicated `sku` | Prefer SKU as scan/link key when barcode absent; resolve collisions per shop |
| `Product.barcode` | `barcode` | Fallback when variant has no barcode/sku usable as scan |
| Locale titles | `name` | Shop locale policy: `nameCkb` default for IQ shops, else `nameEn`; variant title overrides SPU |
| `Category` leaf | `categories` row | Create-or-map by slug or display name; keep POS category local |
| `brand` | _(gap)_ | Phase 2: optional POS field **or** prefix into `summary` |
| `summary` | `summary` | Direct |
| SPU `size` / variant `attributes` | `size` | Flatten axes text; POS has no matrix |
| `retailPrice` / `salePrice` | `price` | Variant retail wins; else SPU sale/list |
| `wholesalePrice` / tiers | `wholesale_price` / `wholesaler_price` | Map MOQ tiers → two POS columns by policy |
| `costPrice` / `sourceCostIqd` | `current_wac` | **Import seed only** once; afterward POS WAC from purchases wins |
| `image` / variant `imageUrl` | `image_path` / `images_json` | Download into POS photo store; rewrite paths |
| `isAvailable` | `deleted_at` / hide | Availability ≠ qty; do not zero stock from listing flag |
| `sellerId` → `Seller` | `suppliers` (+ link) | Optional: map seller → local supplier contact via `marketplace_seller_id` |
| `fulfillmentMode` DROPSHIP | _(none)_ | Out of scope for till stock |
| Marketplace `ProductVariant.stock` | POS `stock` / balances | **Do not sync qty marketplace→POS as SoT** (see SoT) |

#### 1d. Proposed source-of-truth rules (no DB merge)

Two systems remain separate: **Prisma Postgres (marketplace)** and **POS Nest Postgres + device SQLite**. Bridge is an application-level link, not a shared schema.

| Concern | Source of truth | Loser / notes |
|---------|-----------------|---------------|
| Listing identity (SPU/SKU, titles, marketplace category, brand, listing images, public price list) | **Marketplace Prisma** for *linked* SKUs | POS may cache a snapshot; re-import refreshes catalog fields |
| Till barcode used at scan (after link) | **Agreed link key** (see 1e); POS stores the working barcode | Changing barcode on one side requires explicit re-link |
| On-hand qty, lots, transfers, counts, reservations | **POS** (`stock_*` + invoices) | Marketplace `ProductVariant.stock` is storefront listing qty only |
| WAC / purchase cost after first receipt | **POS** (`current_wac`, purchase invoices) | Marketplace `costPrice` may seed on first import only |
| Sales, returns, debt, cash drawer | **POS** (existing phone↔PC live sync SoT) | Marketplace orders are a different ledger |
| Open cart / unfinished sale | Device-local POS | Unchanged |
| Unlinked POS products | **POS only** | Local SKUs never appear on marketplace unless separately listed |
| Unlinked marketplace products | **Marketplace only** | Not pulled until an explicit link/import |

**Conflict sketch (phase 4 — not implemented):** last-writer-wins on *catalog snapshot* fields from marketplace import timestamp; never overwrite POS stock/WAC/sales from catalog pull; dual-edit of price on both sides → prefer marketplace for linked SKUs unless shop sets “POS price override” flag (future).

#### 1e. Proposed link keys

Stable mapping should live in a **POS-side link table or nullable columns** (phase 2 design), e.g. conceptually:

`pos_product_links (pos_product_id, marketplace_variant_id, marketplace_product_id, marketplace_seller_id, link_sku, link_barcode, linked_at, last_catalog_sync_at)`

| Priority | Key | Rule |
|----------|-----|------|
| 1 | `marketplace_variant_id` | Canonical once linked (UUID) |
| 2 | `ProductVariant.sku` | Unique in marketplace; match to POS `barcode` or future `sku` |
| 3 | GTIN/`Product.barcode` | When SKU missing or non-scannable; watch collisions across sellers |
| 4 | `(marketplace_seller_id, sku)` | Disambiguate if global SKU uniqueness ever relaxes |
| Seller map | `Seller.id` ↔ POS `suppliers.id` | Optional contact link via `marketplace_seller_id` on supplier row — **not** identity merge |

**Non-keys:** do not use product display name alone; do not assume POS `products.id` == Prisma `Product.id`.

#### 1f. Out of scope / non-goals (explicit)

- **No** merging Prisma schema into `lani_center_pos` / POS Nest / Flutter SQLite.
- **No** shared physical database or foreign keys across marketplace ↔ POS Nest.
- **No** sync engine, cron, webhook, or `/api/pos` bridge endpoints in this goal’s waiting period.
- **No** Prisma migrations for the bridge until parity unlocks (phase 2+).
- **No** dropship fulfillment (`fulfillmentMode=DROPSHIP`) driving till stock.
- **No** marketplace order/settlement/wallet coupling into POS sales ledger.
- **No** replacing phone↔Windows Drive Bridge or live sync with supplier catalog sync.
- **No** marking phone↔Windows parity complete from this planning work.

#### 1g. Phased implementation checklist (when parity unlocks)

Do not start these until Phase E DoD passes on physical Android + Windows and main-API redeploy is done.

**Phase 2 — Schema alignment (POS only, still two DBs)**

- [ ] Add POS link storage (`marketplace_variant_id` / link table) + optional `marketplace_seller_id` on `suppliers`
- [ ] Decide barcode vs SKU column on POS; document collision UX
- [ ] Locale + price-tier → flat POS column policy written as acceptance tests (no live sync yet)
- [ ] Image pull path design (CDN → POS photo store) without shipping the downloader

**Phase 3 — Sync / bridge**

- [ ] Read-only catalog import API (seller-scoped) → POS Nest → devices via existing POS sync
- [ ] Explicit “link SKU” / “unlink” actions in POS UI
- [ ] Directional rules: catalog fields marketplace→POS; stock/WAC stay POS
- [ ] Idempotent import by `marketplace_variant_id`

**Phase 4 — Conflicts + QA**

- [ ] Price override flag (optional) + conflict fixtures
- [ ] QA: link by SKU, barcode fallback, seller map, refuse dropship stock overwrite
- [ ] Regression: phone↔Windows live sync + Drive Bridge unchanged for unlinked and linked SKUs

---

**Reminder:** Parity / DoD is still **incomplete**. Supplier ↔ POS remains **QUEUED**. This section deepens Phase 1 inventory only.
