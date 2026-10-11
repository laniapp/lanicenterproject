# Phase E smoke evidence (agent environment)

## AWAITING HUMAN

Agent-side parity work is exhausted. **Do not mark Definition of Done complete** until the blockers below are cleared on real devices / ops hosts. **Supplier ↔ POS remains QUEUED** — no sync implementation.

Re-check cloud `/api/pos` after main-API redeploy: `scripts/verify-pos-api-proxy.sh` (Flutter health 200 + Content-Type-only login 401; 404 = FAIL).

### 1. Physical Android Phase E

```bash
# APK path (local build) or CI artifact lanicenter-pos-android-debug
adb install -r lanicenter_pos/build/app/outputs/flutter-apk/app-debug.apk
# Package: com.lanicenter.pos
# Offline login: admin / Lonaxan21
# Live sync URL: https://api.lanicenter.com/api/pos  (real Nest user; local seed admin1/admin1 on :3002)
```

Run E1–E10 + E12 per `docs/POS_PHONE_PC_PARITY.md` → Physical QA handoff. Emulator ANR is **not** DoD.

### 2. Windows Setup (Actions or packaging host)

```bash
# Preferred: Actions → POS Windows → Run workflow on cursor/rename-sana-to-lani-f9e2
# Artifacts: lanicenter-pos-windows-bundle (+ lanicenter-pos-windows-setup when Inno succeeds)
# Or packaging host: packaging/apps.json app id pos → server/public/pos/releases/*.exe
```

Install Setup.exe; run E1/E2/E4–E11 (+ E12 hidden).

### 3. Main API redeploy (production host)

```bash
# See server/docs/builds-only-host.md — service lanicenter-api.service (:3010)
cd /path/to/lanicenterproject
git fetch origin && git checkout cursor/rename-sana-to-lani-f9e2
cd server && npm ci && npm run build
sudo systemctl restart lanicenter-api.service

curl -sS -o /dev/null -w '%{http_code}\n' -X POST https://api.lanicenter.com/api/pos/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"x","password":"y"}'
# expect 401 (Nest reached), not 404
```

### 4. `gh` auth to run workflows

```bash
gh auth login
# or: export GH_TOKEN=<PAT with actions:write + contents:read>
gh workflow run pos-windows.yml --ref cursor/rename-sana-to-lani-f9e2
gh workflow run pos-android.yml --ref cursor/rename-sana-to-lani-f9e2
gh run list --workflow=pos-windows.yml --limit 3
```

UI fallback: Actions → **POS Windows** / **POS Android** → Run workflow.

### 5. Confirm supplier goal remains queued

**Still QUEUED.** Contract stub only: [`docs/POS_SUPPLIER_CATALOG_MAPPING.stub.json`](POS_SUPPLIER_CATALOG_MAPPING.stub.json) (see `docs/POS_PHONE_PC_PARITY.md` → Next goal). **Do not implement** bridge/sync until Phase E DoD passes.

---

This is **not** full goal completion. Real Android device + Windows PC QA still required for Definition of Done.

**Parity complete?** **NO**

**Supplier ↔ POS DB link goal:** **QUEUED** — blocked until Phase E + Definition of Done are fully verified. Do not start implementation.

## Re-audit summary (this session)

Status vocabulary: **Proven** / **Partial** / **Blocked** / **Needs-user-device** / **N/A**.

| # | Scenario | Linux desktop (agent) | Phone (emulator) | Windows | Notes |
|---|----------|----------------------:|------------------:|---------|-------|
| E1 | Login + role menu | **Proven** | **Proven** (admin→Manager) | **Needs-user-device** | Offline `admin`/`Lonaxan21`; Kurdish RTL login |
| E2 | Add product + photo (gallery) | **Partial** | **Needs-user-device** | **Needs-user-device** | Not re-run this session |
| E3 | Camera photo | **N/A** (desktop) | **Needs-user-device** | **N/A** | Phone-only hardware |
| E4 | Data-entry hides Cashier | **Proven** | **Partial** (toggle + **automated phone-shell** nav hide; physical gesture **Blocked**) | **Needs-user-device** | Widget shell: `MainDrawer` Cashier absent when `phoneDataEntryMode=true`. Emulator SystemUI ANR still blocks physical drawer screenshot |
| E5 | Till mode shows Cashier + sale | **Proven** | **Partial** (Cashier entry + cash sale **automated phone-shell**; physical till **Needs-user-device**) | **Needs-user-device** | Widget shell: Cashier present + barcode→cart→cash→`sale_invoices` + cart clear Proven. Physical device still required for DoD |
| E6 | Live sync sale on peer | **Partial** (HTTP dual-client Proven) | **Partial** (enable-dialog **automated phone-shell**; peer sale UI **Blocked**) | **Needs-user-device** | SettingsScreen live-sync ON → confirm dialog title/body/Cancel Proven in widget test; dual Flutter GUI still Needs-user-device |
| E7 | Drive Publish → peer Import | **Partial** (offline merge Proven) | **Needs-user-device** | **Needs-user-device** | No Google OAuth in agent VM |
| E8 | Live sync ON → Bridge publish warns | **Partial** (widget/fake Drive Proven) | **Needs-user-device** | **Needs-user-device** | `e8_live_sync_drive_warn_test.dart`; real Drive UI still needed |
| E9 | Emergency/local restore blocked while sync ON | **Proven** | **Needs-user-device** | **Needs-user-device** | prior |
| E10 | PDF barcode/label | **Proven** | **Partial** (screen open) | **Needs-user-device** | Barcode PDF UI open; PDF generate not exercised |
| E11 | Sticker printer | **N/A** on Linux | **N/A** | **Needs-user-device** | Windows/desktop stickers only |
| E12 | Server Manager Linux-only | **Proven** | **Proven** (hidden) | **Proven** (hidden expected) | prior |

### Phone emulator QA (2026-10-11 agent session)

- Emulator **usable** (earlier): `emulator-5554` / AVD `lani_pos_phone`, `sys.boot_completed=1`, package `com.lanicenter.pos`.
- Install: existing `lanicenter_pos/build/app/outputs/flutter-apk/app-debug.apk` + profile APK (`app-profile.apk`) for better TCG responsiveness. Intermittent ANR dialogs still occur (Wait/dismiss); not DoD.
- **E1 PASS**: seed offline login `admin` / `Lonaxan21` → Manager (`بەڕێوەبەر`). Artifacts: `pos_phone_e1_login_ui.png`, `pos_phone_e1_login_filled.png`, `pos_phone_e1_manager_home.png`.
- **Settings PASS**: drawer → `ڕێکخستنەکان`. Artifact: `pos_phone_settings.png`, `pos_phone_nav_menu.png`.
- **E4 Partial PASS**: toggled `دۆخی تۆمارکردن (شاردنەوەی کاشێر)` OFF then ON; prefs `flutter.phoneDataEntryMode=true`. Artifacts: `pos_phone_e4_data_entry_before.png`, `pos_phone_e4_data_entry_off.png`, `pos_phone_e4_data_entry_on.png`. Did **not** re-verify Cashier menu row hide after toggle.
- **E10 Partial PASS**: opened `چاپکردنی بارکۆد` with `چاپکردنی PDF` control visible. Artifact: `pos_phone_e10_barcode_pdf.png`. Did **not** generate/share a PDF.
- **Parity complete?** Still **NO** (Windows + physical device + remaining E rows).
- **Supplier ↔ POS DB link:** still **QUEUED** (no implementation).

### Phone emulator QA continuation (2026-10-11 later — E4 nav / E5 / live-sync dialog)

Goal: with data-entry ON confirm Cashier hidden in nav drawer; till mode + cash sale; Settings live cloud sync ON confirmation dialog (cancel).

| Step | Result | Notes / artifacts |
|------|--------|-------------------|
| Prefs still data-entry ON | **Yes** | `flutter.phoneDataEntryMode=true` in `pos_phone_e_prefs_final.xml` |
| Open drawer → Cashier hidden | **Blocked** | Stuck POS ANR → soft reboot → cold qemu restart (`-memory 3072 -cores 4`). After boot: chronic **System UI / Pixel Launcher** ANR; framebuffer often blank/near-blank. No valid drawer screenshot. |
| Data-entry OFF → Cashier + cash sale | **Blocked** | Never reached till UI after restart |
| Live sync ON confirm dialog | **Blocked** | Never reached Settings sync toggle after restart |
| Diagnostic (ANR overlays) | Captured | `pos_phone_e_pre_qa.png` (Digital Wellbeing ANR over login), `pos_phone_e_fresh_boot_app.png` (Pixel Launcher ANR), `pos_phone_e_final_blocked.png` / blank caps (invalid for DoD) |

**Newly Proven this continuation (manual emulator):** none of E4-nav / E5-phone / live-sync-dialog.

**Parity complete?** Still **NO**. **Supplier ↔ POS:** still **QUEUED** (no implementation).

### Phone-shell automated proof (2026-10-11 — Flutter widget harness)

Emulator SystemUI/Launcher ANR blocked physical drawer gestures. Advanced E4-nav / E5 till-entry + cash sale / live-sync enable-dialog with a **focused widget test** pumping `MainDrawer` + `SettingsScreen` + `CashierScreen` (temp SQLite via `DatabaseHelper.debugSetDbPathForTest` + `tester.runAsync`) and real providers after seed-admin login state (`admin` / `Lonaxan21`). **Evidence class: automated phone-shell — not physical-device DoD.**

| Step | Result | Notes |
|------|--------|-------|
| Seed admin login state | **PASS** | `UserProvider.debugSetCurrentUserForTest` with `admin`/`Lonaxan21` (same seed as offline SQLite) |
| E4 data-entry ON → Cashier hidden | **PASS** | `Key('drawer_cashier')` / text `Cashier` absent |
| E5 data-entry OFF → Cashier present | **PASS** | Tap selects `CashierScreen.routeName` |
| E5 cash sale (temp SQLite + CashierScreen) | **PASS** | Seed product → barcode add → Payment→Cash→`Key('cashier_complete_sale')` → `sale_invoices` row + cart cleared (sqflite via `tester.runAsync`) |
| Settings data-entry switch | **PASS** | `Key('settings_phone_data_entry_switch')` toggles `phoneDataEntryMode` |
| Live sync ON confirm dialog → Cancel | **PASS** | Title `Live sync + Drive Bridge`, SoT body, Cancel; sync stays OFF |
| Animator-scale emulator UI retry | **Skipped** | SystemUI ANR still chronic; not cheap to re-stabilize |

```bash
cd packages/lani_pos
flutter test test/phase_e_phone_shell_test.dart \
  test/e8_live_sync_drive_warn_test.dart \
  test/phase_e_contract_test.dart
# log: /opt/cursor/artifacts/pos_phase_e_phone_shell_test.log
# E5 sale-only: /opt/cursor/artifacts/pos_phase_e_phone_shell_e5_sale.log
# bundle: /opt/cursor/artifacts/pos_phase_e_phone_shell_bundle.log
```

**Parity complete?** Still **NO**. **Supplier ↔ POS:** still **QUEUED** (no implementation).

### Packaging audit (this session)

| Check | Result |
|-------|--------|
| `packaging/apps.json` `pos` entry | **OK** — `lanicenter_pos`, `com.lanicenter.pos`, exe/deb/publish paths |
| `packaging/windows/apps.json` mirror | **OK** — same ids/paths (em-dash `\u2014` encoding only) |
| Icons `iconSrc` / `winIcon` / `setupIcon` | **OK** — files present |
| `publishDir` `server/public/pos/releases` | **OK** |
| pubspec `2.0.1+6` ↔ `AppConstants.appVersion` `2.0.1` | **OK** (host + package) |
| Setup.exe build | **Blocked** on this Linux agent (Windows-only) |

## Cloud `/api/pos` proxy (404 root cause)

**Code fix: YES** (client + proxy gate). Production already proxies when client markers are present.

| Probe | Result |
|-------|--------|
| No client headers (`curl` bare) | **404** by design (`isPosClientAllowed`) |
| Flutter-like OLD: `Content-Type: application/json` only on login | **404** on current cloud (gate) |
| Flutter-like NEW: `Accept` + `X-Client` + `User-Agent` | **health 200**, login reaches Nest (**401** if bad creds) |
| `Authorization: Bearer …` | proxied |

Root cause of “cloud `/api/pos` 404” for POS apps: `SyncApiClient` historically sent only `Content-Type` on login and **no** identity headers on `GET /health`, so the main API gate returned empty **404**. Upstream Nest on the host is healthy.

### Fixes in this branch

1. **`server/src/middleware/posProxy.ts`** — allow `Content-Type: application/json` and `User-Agent: LaniCenter-POS` (still block HTML navigations). Unit test: `npm run test:pos-proxy`.
2. **`packages/lani_pos/lib/sync/sync_api_client.dart`** — always send `Accept` / `X-Client` / `User-Agent`; do **not** send `Content-Type` on GETs (Nest returns 400 on empty JSON body).

### Deploy note (not claimed as cloud E2E here)

- **Flutter header fix** works against **current** production immediately after app update (no main-API redeploy required for Accept/X-Client path).
- **Proxy Content-Type allow-list** needs **main API** (`lanicenter-api` / `:3010`) redeploy from this branch so old Content-Type-only clients stop seeing 404.
- Confirm host units: `lanicenter-pos-api.service` on `127.0.0.1:3000`, `POS_API_ORIGIN` pointing at it.

#### Main API redeploy (production host — not this agent)

Cloud-agent env has **no SSH / Render / systemd access** to the live box. Do **not** force a deploy from CI agents. On the **production Linux host** (see `server/docs/builds-only-host.md`), after checking out this branch:

```bash
# Service: lanicenter-api.service (port 3010) — proxies /api/pos → Nest :3000
cd /path/to/lanicenterproject   # or follow ~/.local/share/lanicenter/current-server
git fetch origin && git checkout cursor/rename-sana-to-lani-f9e2
cd server && npm ci && npm run build
sudo systemctl restart lanicenter-api.service
# optional helper: ./deploy/scripts/ops-ctl.sh restart
```

Verify Content-Type-only path (must be **≠ 404** after redeploy):

```bash
curl -sS -o /dev/null -w '%{http_code}\n' -X POST https://api.lanicenter.com/api/pos/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"x","password":"y"}'
# expect 401 (Nest reached), not 404
curl -sS -H 'Accept: application/json' -H 'X-Client: LaniCenter-POS' \
  https://api.lanicenter.com/api/pos/health
```

**Last agent probe (pre-redeploy):** bare / Content-Type-only → **404**; Accept+X-Client+UA → health **200**.

## E6 live sync — this session

### Migrations / pos-api (local `:3002`)

- `server/pos-api` uses raw `pg`; boot applies `db/migrations/*.sql`, seeds `admin1` / `admin1`.
- Marketplace occupies `:3000` in this agent VM; local Nest used **`:3002`**.

| Check | Result |
|-------|--------|
| `GET /health` local | **PASS** |
| `POST /auth/login` admin1 | **PASS** |
| Cloud with NEW client headers | **proxied** (Nest answers) |
| Cloud bare / Content-Type-only | **404** until main-API redeploy of proxy gate |

### E6 proof level (honest)

| Layer | Result | Notes |
|-------|--------|-------|
| Flutter outbox harness | **PASS** | `test/e6_sale_sync_harness_test.dart` |
| API dual-client push/pull smoke | **PASS** | `npm run test:e6-sync` (unique barcodes) |
| **SyncApiClient dual-device HTTP** | **PASS** | `test/e6_dual_client_http_test.dart` — product + sale + items + stock on peer B |
| Physical two Flutter GUI clients | **NOT RUN** | One Linux POS ~700MB RSS; dual GUI skipped (memory/UI weight). HTTP dual-identity is the regression proof. |
| Cloud dual-client Flutter UI | **NOT RUN** | Header path unblocked for updated clients; full cloud E2E not claimed |

```bash
# Local Nest (agent used :3002)
cd server/pos-api && PORT=3002 ./deploy/scripts/start-api.sh
BASE_URL=http://127.0.0.1:3002 npm run test:e6-sync

# Flutter SyncApiClient dual-client (do not use TestWidgetsFlutterBinding — it stubs HTTP→400)
cd packages/lani_pos
POS_API_BASE=http://127.0.0.1:3002 \
  E6_DUAL_OUT=/opt/cursor/artifacts/pos_e6_flutter_dual_http.json \
  flutter test test/e6_dual_client_http_test.dart

# Main API proxy gate unit test
cd server && npm run test:pos-proxy
```

### Counters sync fix (prior)

`counters` PK is `key` (not `id`). `SyncService.applyChange` upserts counters without `id::text` lookup.

## E7 Drive Bridge — this session (no Google OAuth)

Offline proof of publish → peer safe-merge (sales kept). Does **not** replace physical Drive OAuth QA.

| Layer | Result | Notes |
|-------|--------|-------|
| Bridge zip builders | **PASS** | `BackupPackageHelper.createPackageFromPaths` → `Lani_POS_Bridge_phone.zip` / `_pc.zip` |
| Peer name priority | **PASS** | `GoogleDriveHelper.bridgeDownloadNamePriority(preferPeerBridge: true)` peer first |
| Unpack + safe merge | **PASS** | `applyCloudPackage` + `RestoreProductsHelper.importProductsFromBackup` |
| Sales kept / catalog merge | **PASS** | PC sale retained; new SKU added; shared SKU price/name/photo updated; brand logo installed |
| Drive OAuth + two-device UI | **NOT RUN** | Still required for DoD |

```bash
cd packages/lani_pos
E7_ARTIFACT_DIR=/opt/cursor/artifacts \
  flutter test test/e7_drive_bridge_merge_test.dart
```

### Physical QA handoff (phone + Windows)

Full short checklist (APK, logins, cloud URL, remaining Phase E rows): **`docs/POS_PHONE_PC_PARITY.md` → Physical QA handoff**.

Drive-only steps (E7/E8): same Google account on both devices; live sync may stay ON.

1. **Phone publish:** Settings → Phone ↔ PC Drive Bridge → sign in → **Publish** → snackbar `Lani_POS_Bridge_phone.zip`.
2. **PC import:** **Import from other device (safe merge)** → peer zip + “Sales kept”; PC-only sales remain; phone catalog/photos/logo merge in.
3. **PC publish** → `Lani_POS_Bridge_pc.zip` → **Phone import** (phone sales kept).
4. **E8:** live sync ON → Publish/Import must warn before continuing.
5. Mark phone + Windows columns in `docs/POS_PHONE_PC_PARITY.md` Phase E table.

## E8 Bridge live-sync warn — this session (no Google OAuth)

| Layer | Result | Notes |
|-------|--------|-------|
| Fake `GoogleDriveHelper.isSignedIn` | **PASS** | `debugSetSignedInForTest` |
| Gate: sync ON + Drive signed-in | **PASS** | publish / import / counts all require confirm |
| Widget dialog Cancel / Continue | **PASS** | `LiveSyncDriveConflict.confirmBridgeAction` |
| Settings wiring (signed-in → confirm) | **PASS** | publish now also gates on `isSignedIn` |
| Real Drive OAuth + device UI | **NOT RUN** | Still required for DoD |

```bash
cd packages/lani_pos
flutter test test/e8_live_sync_drive_warn_test.dart \
  test/packaging_parity_test.dart test/phase_e_contract_test.dart
```

## Code-gap audit (this session)

| Area | Code gap? | Notes |
|------|-----------|-------|
| Phase E product features (E1–E12) | **No** | Remaining = device / Windows packaging QA |
| Live sync HTTP + SyncApiClient dual-client | **No** | Proven; dual Flutter GUI still Needs-user-device |
| Drive Bridge merge + E8 warn gate | **No** | Offline/widget Proven; real OAuth Needs-user-device |
| Packaging ids/version/icons | **No** | Setup.exe build = Windows host only |
| `/api/pos` proxy Content-Type allow-list | **No** (code done) | **Ops:** main API redeploy still pending on prod |

**Parity complete?** still **NO** (DoD = physical devices). **Supplier ↔ POS:** still **QUEUED**.

## Still missing for goal complete (Definition of Done)

- Same Phase E rows on a **physical Android phone** (or stable interactive emulator — **SystemUI/Launcher ANR** blocked physical gestures; automated phone-shell covers E4-nav / Cashier entry / E5 cash sale / live-sync dialog — not a DoD substitute)
- Phone physical: drawer gesture screenshot, till **cash sale** on device UI, Settings live-sync confirm on device UI (widget shell is Proven, not DoD)
- Same Phase E rows on **Windows** (incl. sticker printers E11 + Setup.exe)
- E8 Bridge warn with **real** Drive signed-in on device UI (automated fake-Drive path is Proven; not a DoD substitute)
- E6/E7 **two-device Flutter UI** live sync + Drive peer import (OAuth)
- Redeploy main API with proxy gate fix for Content-Type-only clients (ops on prod host)
- Supplier ↔ POS link remains **QUEUED** (do not implement) — stub only: `docs/POS_SUPPLIER_CATALOG_MAPPING.stub.json`

## Automated proof log (agent artifacts)

- `/opt/cursor/artifacts/pos_proxy_gate_test.log` — `isPosClientAllowed` unit tests PASS
- `/opt/cursor/artifacts/pos_e6_api_smoke_rerun.json` — API dual-client smoke PASS
- `/opt/cursor/artifacts/pos_e6_flutter_dual_http.json` — SyncApiClient A→B product/sale/stock PASS
- `/opt/cursor/artifacts/pos_e6_flutter_dual_http.log` — flutter test log
- `/opt/cursor/artifacts/pos_e6_flutter_cloud_header_smoke.log` — cloud old vs new header probes
- `/opt/cursor/artifacts/pos_e7_bridge_merge.json` — E7 offline merge evidence PASS
- `/opt/cursor/artifacts/pos_e7_bridge_merge.log` — flutter test log
- `/opt/cursor/artifacts/pos_e8_live_sync_warn_test.log` — E8 widget/gate + packaging + contracts PASS
- `/opt/cursor/artifacts/pos_phone_e8_session_probe.png` — emulator still system ANR
- `/opt/cursor/artifacts/pos_phone_e_pre_qa.png` — Digital Wellbeing ANR over login (continuation)
- `/opt/cursor/artifacts/pos_phone_e_fresh_boot_app.png` — Pixel Launcher ANR after cold restart
- `/opt/cursor/artifacts/pos_phone_e_prefs_final.xml` — prefs still `phoneDataEntryMode=true`
- `/opt/cursor/artifacts/pos_phase_e_phone_shell_test.log` — E4/E5 entry + E5 cash sale + live-sync Settings widget shell PASS (5/5)
- `/opt/cursor/artifacts/pos_phase_e_phone_shell_e5_sale.log` — E5 Cashier cash sale phone-shell PASS
- `/opt/cursor/artifacts/pos_phase_e_phone_shell_bundle.log` — phone-shell + E8 + contracts PASS
- `/opt/cursor/artifacts/Lani_POS_Bridge_phone.zip` / `Lani_POS_Bridge_pc.zip` — seeded bridge packages
- `/opt/cursor/artifacts/PHASE_E_SMOKE_EVIDENCE.md` — session copy (updated with this file)

## CI packaging workflows (agent session)

| Workflow | Trigger attempt | Status | Artifacts |
|----------|-----------------|--------|-----------|
| `.github/workflows/pos-windows.yml` | `gh workflow run pos-windows.yml --ref cursor/rename-sana-to-lani-f9e2` | **BLOCKED — auth** | None downloaded |
| `.github/workflows/pos-android.yml` | Added this session (`workflow_dispatch`) | **Not run** (same auth block) | Expected: `lanicenter-pos-android-debug` |

**Auth failure (exact user step):** Cloud agent has Origin git auth only; `gh` is not logged in and `origin` has no Actions/`workflow run` command. Origin git token is rejected by `api.github.com` (401 Bad credentials).

```bash
# On a machine with GitHub access to sanacenter/lanicenterproject:
gh auth login
# or: export GH_TOKEN=<PAT with actions:write + contents:read>
gh workflow run pos-windows.yml --ref cursor/rename-sana-to-lani-f9e2
gh workflow run pos-android.yml --ref cursor/pos-android-apk-ci-08e0   # after this branch is pushed
gh run list --workflow=pos-windows.yml --limit 3
gh run watch <run-id>
gh run download <run-id>
```

UI fallback: repo **Actions** → **POS Windows** / **POS Android** → **Run workflow** → pick branch → download artifacts from the completed run.

**Parity / DoD still incomplete. Supplier ↔ POS still QUEUED.**
