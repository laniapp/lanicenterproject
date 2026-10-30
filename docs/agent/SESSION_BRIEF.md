# Session brief (rolling)

- **area/supplier:** `4fa043a` — sign-in only. Wordmark size, Iraq phone field, method icons. Create account stays on the buyer app.
- **area/admin:** `f09dee2` — phone dock matches the buyer floating bar. Page headers use the same glass title bar. Sign-in stays password and phone only.
- **main:** includes `area/server` (shopping assistant, Badini, real Plus payment, buyer memory) and `area/buyer` (chat cards, light mode, profile photo, map credit). Supplier and admin login work is not on `main`.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- Never commit secrets. Never force-push `main`.
