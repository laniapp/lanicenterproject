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
| 1 | Login + role menu | Partial → Blocked (ANR) | Needs-user-device | Proven | NO |
| 2 | Add product + photo (gallery) | Blocked (ANR) | Needs-user-device | Partial | NO |
| 3 | Camera photo | Needs-user-device | N/A | N/A | NO |
| 4 | Data-entry mode hides Cashier | Blocked (ANR) | Needs-user-device | Proven | NO |
| 5 | Till mode shows Cashier + complete sale | Blocked (ANR) | Needs-user-device | Proven | NO |
| 6 | Live sync sale appears on peer | Needs-user-device | Needs-user-device | Partial (HTTP dual-client) | NO |
| 7 | Drive Publish → peer Import (sales kept) | Needs-user-device | Needs-user-device | Partial (offline merge) | NO |
| 8 | Live sync ON → Bridge publish warns | Blocked (ANR) | Needs-user-device | Partial (fake Drive widget) | NO |
| 9 | Emergency restore blocked while sync ON | Blocked (ANR) | Needs-user-device | Proven | NO |
| 10 | PDF barcode/label | Blocked (ANR) | Needs-user-device | Proven | NO |
| 11 | Sticker printer | N/A | Needs-user-device | N/A | NO |
| 12 | Server Manager visible only on Linux | Proven (hidden) | Proven (hidden) | Proven | Partial* |

\*E12 intentional host gating is Proven in code/UI; phone+Windows “hidden” is expected, not a full DoD pass alone.

Agent evidence log (not DoD): `docs/PHASE_E_SMOKE_EVIDENCE.md` / `/opt/cursor/artifacts/PHASE_E_SMOKE_EVIDENCE.md`. **Parity / DoD still incomplete.**

### Physical QA runbook — Drive Bridge (E7/E8)

1. Same Google account on phone and Windows. Live sync may stay ON; accept Bridge handoff confirms.
2. Phone: Settings → Phone ↔ PC Drive Bridge → **Publish** → `Lani_POS_Bridge_phone.zip`.
3. Windows: **Import from other device (safe merge)** → snackbar shows peer zip + Sales kept; PC-only sales remain; phone catalog/photos/logo merge in.
4. Reverse: Windows **Publish** → `Lani_POS_Bridge_pc.zip` → phone **Import** (sales on phone kept).
5. E8: with live sync ON, Publish/Import must warn before continuing.
6. Automated offline proof (not a DoD substitute): `packages/lani_pos/test/e7_drive_bridge_merge_test.dart`.
7. Automated E8 warn proof (fake Drive signed-in; not a DoD substitute): `packages/lani_pos/test/e8_live_sync_drive_warn_test.dart`.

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

## Next goal (queued — do not start yet)

**Lani POS ↔ supplier database link** — begin **only after** this phone↔Windows parity goal is complete and verified (Phase E + Definition of Done above). Do not interrupt parity work.

**Objective:** Link `packages/lani_pos` / `lanicenter_pos` with the Lani supplier/marketplace catalog so parts/products stay consistent; perfect related schema and add missing integration pieces.

**Phases (deferred):** (1) inventory marketplace Prisma vs POS/`lani_center_pos` entities and define SoT/ID mapping; (2) schema alignment without merging DBs; (3) sync/bridge between supplier catalog APIs and POS sync; (4) conflict rules + QA.
