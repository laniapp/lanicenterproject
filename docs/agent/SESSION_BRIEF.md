# Session brief (rolling)

- **STOP other Cursor:** pull tip `a85afcf` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject` (this chat on `area/buyer`). Linux: `/home/adminuser/Documents/flutterprojects/lanicenterproject` (on `area/supplier`).
- Primary git: Forgejo `origin`. GitHub `github-backup` is the cold copy only.
- Every `area/*` is at `a85afcf` (`a85afcf4161bc126f75a5316b9a66ee6601ff04c`) on Forgejo and GitHub. Verify: `./scripts/sync-both.sh` must print OK.
- `main` is still at `513896a` until Shankar merges: http://100.109.172.92:3040/lani/lanicenterproject/compare/main...owner/full-match
- Merged into this tip: supplier KYC, buyer dark-mode + design pack, server KYC API, admin KYC review, `scripts/sync-both.sh`.
- Roster: supplier claimed by Shankar Mardan; design by randa-mac; support by rand.bahadinpsn@gmail.com; server/buyer/admin/pos free.
- Linux stash stays unapplied: `linux-local-dirt-2026-10-29`. Do not open `/opt/lanicenter/repo`.
- Live API `/opt/lanicenter/server` matches this tip (504 tracked source files). Secrets/mail/uploads untouched. DB migrate status up to date. API restarted healthy.
- Before every edit: `./scripts/sync-both.sh`. Never `git reset --hard` for sync. Never force-push `main`.
- Roles: Shankar owner / Rand worker.
