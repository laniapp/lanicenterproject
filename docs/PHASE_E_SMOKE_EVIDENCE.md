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
| E6 | Live sync sale on peer | **LOCAL DUAL-CLIENT PROVEN** | NOT RUN | NOT RUN | SyncApiClient HTTP A→B; dual Flutter UI not run |
| E7 | Drive Publish → peer Import | NOT RUN | NOT RUN | NOT RUN | Needs Google OAuth + peer |
| E8 | Live sync ON → Bridge publish warns | **PARTIAL** | BLOCKED | NOT RUN | Drive not signed in |
| E9 | Emergency/local restore blocked while sync ON | **PROVEN** | BLOCKED | NOT RUN | prior |
| E10 | PDF barcode/label | **PROVEN** | BLOCKED | NOT RUN | prior |
| E11 | Sticker printer | **N/A on Linux** | N/A | NOT RUN | Windows/desktop stickers only |
| E12 | Server Manager Linux-only | **PROVEN** | hidden | hidden (expected) | prior |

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

## Still missing for goal complete (Definition of Done)

- Same Phase E rows on a **physical Android phone** (or stable interactive emulator — ANR cleared)
- Same Phase E rows on **Windows** (incl. sticker printers E11 + Setup.exe)
- E8 Bridge **publish** warn with Drive signed in
- E6/E7 **two-device Flutter UI** live sync + Drive peer import
- Redeploy main API with proxy gate fix for Content-Type-only clients
- Supplier ↔ POS link remains **QUEUED** (do not implement)

## Automated proof log (agent artifacts)

- `/opt/cursor/artifacts/pos_proxy_gate_test.log` — `isPosClientAllowed` unit tests PASS
- `/opt/cursor/artifacts/pos_e6_api_smoke_rerun.json` — API dual-client smoke PASS
- `/opt/cursor/artifacts/pos_e6_flutter_dual_http.json` — SyncApiClient A→B product/sale/stock PASS
- `/opt/cursor/artifacts/pos_e6_flutter_dual_http.log` — flutter test log
- `/opt/cursor/artifacts/pos_e6_flutter_cloud_header_smoke.log` — cloud old vs new header probes
- `/opt/cursor/artifacts/PHASE_E_SMOKE_EVIDENCE.md` — session copy (updated with this file)
