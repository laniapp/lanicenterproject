# Session brief (rolling)

- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject` (this chat on `area/buyer`). Linux: `/home/adminuser/Documents/flutterprojects/lanicenterproject` (on `area/supplier`).
- Primary git: Forgejo `origin`. GitHub `github-backup` is cold copy only — no auto CI spam (POS/iOS Actions are manual or removed).
- **Economy 6-phase shipped:** Kurdish Sorani/Badini alwaysApply rule; `dataLane` kept, TEST actors flipped PUBLIC; MWAPI 2-tier (`AI_MODEL_FAST` / `AI_MODEL_KURDISH`) + prompt/response cache; `normalizeKurdishText`; `packages/lani_map` = flutter_map + OSM (Google Maps keys stripped).
- MWAPI key lives only in `server/.env` (`MWAPI_API_KEY`) — never commit. Root monorepo `.env` may hold `CLAUDE_API_KEY` alias.
- Guest storefront `/api/storefront/products` returns PUBLIC catalog HTTP 200.
- Every `area/*` tip must stay identical. `./scripts/sync-both.sh` must print OK.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker.
