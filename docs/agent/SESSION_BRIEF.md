# Session brief (rolling)

- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject` (this chat on `area/buyer`). Linux: `/home/adminuser/Documents/flutterprojects/lanicenterproject` (on `area/supplier`).
- Primary git: Forgejo `origin`. GitHub `github-backup` is cold copy only — no auto CI spam (POS/iOS Actions are manual or removed).
- Liquid Glass CI deleted; `LANI_LIQUID_GLASS_SDK` stripped from buyer iOS configs. Chrome stays solid.
- POS Windows builds silence MSVC STL1011; POS Android frees runner disk before Gradle.
- Every `area/*` tip must stay identical. `./scripts/sync-both.sh` must print OK.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker.
