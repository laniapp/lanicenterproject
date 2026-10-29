# Session brief (rolling)

- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject` (this chat on `area/buyer`). Linux: `/home/adminuser/Documents/flutterprojects/lanicenterproject` (on `area/supplier`).
- Primary git: Forgejo `origin`. GitHub `github-backup` is the cold copy only.
- Every `area/*` tip is identical on Forgejo and GitHub. `main` is merged (`e21339d`, PR #12). `./scripts/sync-both.sh` must print OK.
- Merged: supplier KYC, buyer dark-mode + design pack, server KYC API, admin KYC review, `scripts/sync-both.sh`.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com; server/buyer/admin/pos free.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- Live API `/opt/lanicenter/server` matches the area tip. Secrets/mail/uploads untouched.
- Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker.
