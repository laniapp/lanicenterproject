# Session brief (rolling)

- **STOP other Cursor:** do not commit on old tips. `git fetch origin` then check out the same tip both machines use.
- Both folders must match: Mac `/Users/rand/Projects/lanicenterproject` and Linux `/home/adminuser/Documents/flutterprojects/lanicenterproject`.
- Primary git: Forgejo `origin`. GitHub `github-backup` is the cold copy only.
- Full-match: every `area/*` and `main` point at the same commit after this push. Verify with `./scripts/sync-both.sh` (must print OK).
- Merged tips: supplier `afb444f`, buyer `7e0af3b` (includes design `5bbd483`), server `f217970`, admin `e89bf75`.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com; server/buyer/admin/pos free.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- Before every edit: `./scripts/sync-both.sh`. Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker. Device: Honor only for this Mac chat; do not touch phone audio.
