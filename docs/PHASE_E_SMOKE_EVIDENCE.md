# Phase E smoke evidence (agent environment)

This is **not** full goal completion. Real Android device + Windows PC QA still required for Definition of Done.

**Parity complete?** **NO**

**Supplier ↔ POS DB link goal:** **QUEUED** — blocked until Phase E + Definition of Done are fully verified. Do not start implementation.

## Re-audit summary (this session)

| # | Scenario | Linux desktop (agent) | Phone (emulator) | Windows | Notes |
|---|----------|----------------------:|------------------:|---------|-------|
| E1 | Login + role menu | **PROVEN** | Partial (login→Manager) | NOT RUN | prior artifacts |
| E2 | Add product + photo (gallery) | **PARTIAL** | BLOCKED | NOT RUN | prior |
| E3 | Camera photo | N/A (desktop) | BLOCKED | N/A | Phone-only hardware |
| E4 | Data-entry hides Cashier | **PROVEN** | BLOCKED | NOT RUN | prior |
| E5 | Till mode shows Cashier + sale | **PROVEN (sale complete)** | BLOCKED | NOT RUN | invoice `6e9b6bf5-…` |
| E6 | Live sync sale on peer | **LOCAL API PROVEN** | NOT RUN | NOT RUN | See E6 section — not physical two-device |
| E7 | Drive Publish → peer Import | NOT RUN | NOT RUN | NOT RUN | Needs Google OAuth + peer |
| E8 | Live sync ON → Bridge publish warns | **PARTIAL** | BLOCKED | NOT RUN | Drive not signed in |
| E9 | Emergency/local restore blocked while sync ON | **PROVEN** | BLOCKED | NOT RUN | prior |
| E10 | PDF barcode/label | **PROVEN** | BLOCKED | NOT RUN | prior |
| E11 | Sticker printer | **N/A on Linux** | N/A | NOT RUN | Windows/desktop stickers only |
| E12 | Server Manager Linux-only | **PROVEN** | hidden | hidden (expected) | prior |

## E6 live sync — advanced this session

### Migrations approach

- `server/pos-api` uses raw `pg` (not TypeORM/Prisma).
- On boot: `DatabaseService.runMigrations()` applies sorted `db/migrations/*.sql`, records ids in `schema_migrations` (transactional), then `ensureDefaultAdmin()` seeds `admin1` / `admin1`.
- Baseline file: `server/pos-api/db/migrations/001_baseline.sql` (users, sync_changes, devices, entity tables, default locations).

### pos-api health (local)

| Check | Result |
|-------|--------|
| Fresh empty DB boot | **PASS** — Applied `001_baseline.sql`, seeded admin |
| `GET /health` | `{"status":"ok","db":true}` |
| `POST /auth/login` admin1 | **PASS** |
| Cloud `https://api.lanicenter.com/api/pos/auth/login` | **404** (still) |

### E6 proof level (honest)

| Layer | Result | Notes |
|-------|--------|-------|
| Flutter outbox harness | **PASS** | `test/e6_sale_sync_harness_test.dart` |
| API dual-client push/pull smoke | **PASS** | `npm run test:e6-sync` → `scripts/e6-sync-smoke.mjs` |
| Real E5 sqlite outbox → API → peer pull | **PASS** | sale/items/stock_movements |
| Physical two Flutter clients / phone+PC | **NOT RUN** | Still required for DoD |
| Cloud dual-client | **BLOCKED** | auth 404 on public `/api/pos` |

```bash
cd server/pos-api
# ensure Postgres + deploy/.env, then:
./deploy/scripts/start-api.sh
BASE_URL=http://127.0.0.1:3000 npm run test:e6-sync
```

### Counters sync fix

`counters` PK is `key` (not `id`). `SyncService.applyChange` now upserts counters without `id::text` lookup.

## Still missing for goal complete (Definition of Done)

- Same Phase E rows on a **physical Android phone** (or stable interactive emulator — ANR cleared)
- Same Phase E rows on **Windows** (incl. sticker printers E11 + Setup.exe)
- E8 Bridge **publish** warn with Drive signed in
- E6/E7 **two-device Flutter UI** live sync + Drive peer import (local API path unblocked; cloud proxy still 404)
- Supplier ↔ POS link remains **QUEUED** (do not implement)

## Automated proof log (agent artifacts)

- `/opt/cursor/artifacts/pos_e6_api_smoke.log` — dual-client API smoke PASS
- `/opt/cursor/artifacts/pos_e6_real_outbox_push.json` — real E5 sale push/pull PASS
- `/opt/cursor/artifacts/pos_e6_harness.log` — Flutter harness PASS
- `/opt/cursor/artifacts/PHASE_E_SMOKE_EVIDENCE.md` — full session copy
