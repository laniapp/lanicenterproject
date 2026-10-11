# Phase E smoke evidence (agent environment)

This is **not** full goal completion. Real Android device + Windows PC QA still required for Definition of Done.

**Parity complete?** **NO**

**Supplier ↔ POS DB link goal:** **QUEUED** — blocked until Phase E + Definition of Done are fully verified. Do not start implementation.

## Re-audit summary (this session)

| # | Scenario | Linux desktop (agent) | Phone (emulator) | Windows | Notes |
|---|----------|----------------------:|------------------:|---------|-------|
| E1 | Login + role menu | **PROVEN** | Partial (login→Manager) | NOT RUN | `pos_e1_login.png`, phone `pos_phone_e1_*` |
| E2 | Add product + photo (gallery) | **PARTIAL** (manual CRUD product, no gallery photo) | BLOCKED | NOT RUN | `pos_e5_sale_product_saved.png` — E5 Smoke Product |
| E3 | Camera photo | N/A (desktop) | BLOCKED | N/A | Phone-only hardware |
| E4 | Data-entry hides Cashier | **PROVEN** | BLOCKED | NOT RUN | Drawer has no Cashier; `pos_e4_cashier_hidden.png` |
| E5 | Till mode shows Cashier + sale | **PROVEN (sale complete)** | BLOCKED | NOT RUN | See E5 artifacts below; cash invoice in sqlite |
| E6 | Live sync sale on peer | **HARNESS ONLY** | NOT RUN | NOT RUN | Local outbox harness PASS; dual-client cloud blocked |
| E7 | Drive Publish → peer Import | NOT RUN | NOT RUN | NOT RUN | Needs Google OAuth + peer |
| E8 | Live sync ON → Bridge publish warns | **PARTIAL** | BLOCKED | NOT RUN | Sync ON proven; **publish warn UI blocked** (Drive not signed in) |
| E9 | Emergency/local restore blocked while sync ON | **PROVEN (local restore dialog)** | BLOCKED | NOT RUN | `pos_e9_restore_blocked.png` |
| E10 | PDF barcode/label | **PROVEN** (PDF button) | BLOCKED | NOT RUN | `pos_e10_barcode.png` |
| E11 | Sticker printer | **N/A on Linux** | N/A | NOT RUN | Windows/desktop stickers only |
| E12 | Server Manager Linux-only | **PROVEN** | hidden | hidden (expected) | `pos_e12_server_manager.png` |

## E5 complete sale (this session) — YES

Credentials: `admin` / `Lonaxan21`. Till mode: `phoneDataEntryMode=false`.

| Step | Artifact / proof |
|------|------------------|
| Data-entry OFF | prefs + `pos_e5_sale_data_entry_off.png` |
| Manual product CRUD | `pos_e5_sale_product_saved.png` — **E5 Smoke Product** / `NB-000001` |
| Cashier cart | `pos_e5_sale_cart_filled.png` |
| Payment + stock override | `pos_e5_sale_pay_dlg.png`, `pos_e5_sale_override.png` |
| After complete (empty cart) | `pos_e5_sale_done.png`, `pos_e5_sale_success.png` |
| Walkthrough video | `pos_e5_sale_complete_walkthrough.mp4` |
| Sqlite | `sale_invoices`: cash **2000.0**; item qty **2** @ **1000.0** (`6e9b6bf5-…`) |

**Bug fixed to unblock sale with live sync ON:** `SyncOutbox.enqueue` / `SyncHooks` must not run inside an open sqlite transaction (deadlock). Commit `61f7b7e`.

## E6 live sync peer — harness, not cloud E2E

| Attempt | Result |
|---------|--------|
| Cloud `https://api.lanicenter.com/api/pos` | **404** on `/auth/login` (sync errors in POS log) |
| Local `server/pos-api` + Postgres | DB created; **blocker:** repo has **no** `db/migrations` — API crashes on missing `users` table |
| Dual POS data dirs | Not run (no healthy API peer) |
| Local harness | **PASS** — `test/e6_sale_sync_harness_test.dart` proves sale outbox contains mapped `sale_invoices` / `sale_invoice_items` / `stock_movements` for the E5 invoice |

Log: `/opt/cursor/artifacts/pos_e6_harness.log`

## E8 Bridge publish warn

**BLOCKED** — Google Drive not signed in (`flutter.google_drive_scope_version` only; no OAuth session). Do not invent OAuth. Code contract still: publish → `_confirmDriveWhileLiveSync`.

## Phone emulator

**ANR still present** (`Application Not Responding: com.android.systemui`, last ANR ~02:13). No long TCG retry this session.

## Code / contract

- Phase E + parity + E6 harness: contract tests + harness PASS
- Commits on `cursor/rename-sana-to-lani-f9e2`: includes `61f7b7e` (sale txn/outbox deadlock fix)

## Still missing for goal complete (Definition of Done)

- Same Phase E rows on a **physical Android phone** (or stable interactive emulator — ANR cleared)
- Same Phase E rows on **Windows** (incl. sticker printers E11 + Setup.exe)
- E8 Bridge **publish** warn with Drive signed in
- E6/E7 **two-device** live sync + Drive peer import (needs pos-api migrations + credentials)
- Supplier ↔ POS link remains **QUEUED** (do not implement)

## Automated proof log

- `/opt/cursor/artifacts/pos_e6_harness.log` — E6 harness + Phase E contracts PASS
- `/opt/cursor/artifacts/pos_phase_e_tests_e9.log` — prior **23/23** (if present)
