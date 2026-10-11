# Phase E smoke evidence (agent environment)

This is **not** full goal completion. Real Android device + Windows PC QA still required for Definition of Done.

**Parity complete?** **NO**

**Supplier ↔ POS DB link goal:** **QUEUED** — blocked until Phase E + Definition of Done are fully verified. Do not start implementation.

## Re-audit summary (this session)

| # | Scenario | Linux desktop (agent) | Phone (emulator) | Windows | Notes |
|---|----------|----------------------:|------------------:|---------|-------|
| E1 | Login + role menu | **PROVEN** | Partial (login→Manager) | NOT RUN | `pos_e1_login.png`, phone `pos_phone_e1_*` |
| E2 | Add product + photo (gallery) | NOT RUN (empty catalog) | BLOCKED | NOT RUN | |
| E3 | Camera photo | N/A (desktop) | BLOCKED | N/A | Phone-only hardware |
| E4 | Data-entry hides Cashier | **PROVEN** | BLOCKED | NOT RUN | Drawer has no Cashier; `pos_e4_cashier_hidden.png` |
| E5 | Till mode shows Cashier + sale | **PROVEN (Cashier UI)**; sale N/A (0 products) | BLOCKED | NOT RUN | `pos_e5_cashier_screen.png`, `pos_e5_till_cashier_visible.png` |
| E6 | Live sync sale on peer | NOT RUN | NOT RUN | NOT RUN | Needs two devices + working API |
| E7 | Drive Publish → peer Import | NOT RUN | NOT RUN | NOT RUN | Needs Google OAuth + peer |
| E8 | Live sync ON → Bridge publish warns | **PARTIAL** | BLOCKED | NOT RUN | Sync ON + enable-confirm proven; **publish warn UI blocked** (Drive not signed in). Code contract: publish calls `_confirmDriveWhileLiveSync` |
| E9 | Emergency/local restore blocked while sync ON | **PROVEN (local restore dialog)** | BLOCKED | NOT RUN | `pos_e9_restore_blocked.png`; Drive emergency still needs Drive sign-in |
| E10 | PDF barcode/label | **PROVEN** (PDF button) | BLOCKED | NOT RUN | `pos_e10_barcode.png` — Print PDF visible |
| E11 | Sticker printer | **N/A on Linux** | N/A | NOT RUN | Windows/desktop stickers only |
| E12 | Server Manager Linux-only | **PROVEN** | hidden | hidden (expected) | `pos_e12_server_manager.png` / drawer |

## Code / contract
- Phase E + parity unit tests: **23/23 PASS** (`phase_e_contract_test.dart`, `platform_parity_test.dart`, `packaging_parity_test.dart`)
  - Hardened: E4/E5 drawer `hideCashier`; E6 sales/`stock_movements` on sync map; E7 peer-prefer import; E8 publish→`_confirmDriveWhileLiveSync` + bridge locale keys; E9 local restore `showDialog` + `BackupHelper` defense-in-depth
- Live sync enable always confirms; ku/ar/en `live_sync_enable_confirm` + Drive conflict copy
- **P1** `PosPlatform.supportsServerManager` → **Linux only**
- **P3** Local file restore blocked while live sync ON (dialog + BackupHelper guard)
- Commits on `cursor/rename-sana-to-lani-f9e2`: includes `8bb1091` (E9 dialog + contract tests)

## Android APK
- Debug APK build previously succeeded → `build/app/outputs/flutter-apk/app-debug.apk`
- Emulator `sdk_gphone64_x86_64` still attached this session but **ANR storm** (`Application Not Responding: system`) blocks Settings/sync UI

## Phone proof (this agent)
| Check | Result |
|-------|--------|
| Debug APK / install | PASS (prior) |
| Interactive login → Manager | PASS (prior) |
| Settings / sync confirm / data-entry / PDF | **BLOCKED** — system ANR; see `pos_phone_settings_blocked_anr.png` |
| Physical Android Phase E | NOT RUN |

## Desktop UI walkthrough (Linux; shared Flutter UI with Windows)
Credentials: `admin` / `Lonaxan21`. Binary: `lanicenter_pos` linux debug bundle (rebuilt).

| Artifact | Proves |
|----------|--------|
| `pos_e1_login.png` | Login |
| `pos_e5_till_cashier_visible.png` / `pos_e5_cashier_screen.png` | E5 Cashier visible + Cashier screen |
| `pos_e4_cashier_hidden.png` | E4 Cashier absent in drawer (data-entry ON) |
| `pos_e4_data_entry_section.png` | Appearance toggle for data-entry mode |
| `pos_e8_sync_confirm.png` | Enable live sync confirmation dialog |
| `pos_e8_live_sync_on.png` / `pos_e8_sync_on_drive_unsigned.png` | Live sync ON; Drive unsigned (no Publish button) |
| `pos_e9_restore_blocked.png` | Local restore blocked dialog while sync ON |
| `pos_e10_barcode.png` | Barcode screen with **Print PDF** |
| `pos_e12_server_manager.png` | Server Manager in Linux drawer |

## Still missing for goal complete (Definition of Done)
- Same Phase E rows on a **physical Android phone** (or stable interactive emulator)
- Same Phase E rows on **Windows** (incl. sticker printers E11 + Setup.exe)
- E8 Bridge **publish** warn with Drive signed in (OAuth not available in agent)
- E6/E7 two-device live sync + Drive peer import
- Complete sale on till (needs catalog products)

## Automated proof log
- `/opt/cursor/artifacts/pos_phase_e_tests_e9.log` — **23/23 All tests passed**
