# Session brief (rolling)

- **STOP other Cursor:** do not commit on old tips. Pull this SHA and work from it.
- Both folders must match: Mac `/Users/rand/Projects/lanicenterproject` and Linux `/home/adminuser/Documents/flutterprojects/lanicenterproject`.
- Primary git: Forgejo `origin`. GitHub `github-backup` is the cold copy only.
- Full-match merge landed on `owner/full-match` then fast-forwarded every `area/*` and `main`.
- Merged tips: supplier `afb444f`, buyer `7e0af3b` (includes design `5bbd483`), server `f217970`, admin `e89bf75`.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com; server/buyer/admin/pos free.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- API lives at `/opt/lanicenter/server` and was aligned to this merge. Secrets, mail, uploads untouched.
- Before every edit: `./scripts/sync-both.sh`. Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker. Device: Honor only for this Mac chat; do not touch phone audio.
