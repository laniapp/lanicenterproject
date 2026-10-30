# Session brief (rolling)

- **area/supplier:** `4fa043a` — sign-in only. Wordmark size, Iraq phone field, method icons. Create account stays on the buyer app.
- **area/admin:** floating dock + glass title bar. Header actions no longer use FHeaderAction (that was the red banner).
- **main:** includes `area/server` (shopping assistant, Badini, real Plus payment, buyer memory) and `area/buyer` (chat cards, light mode, profile photo, map credit). Supplier and admin login work is not on `main`.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- **Supplier products:** multi-photo pick + Edit Images batch (crop / rotate / remove) on Add product — `area/supplier` `33e4915`.
- **Supplier KYC scanner:** CamScanner ID front/back (corners+loupe+warp+Magic HD) + oval front selfie (true orientation) + unified review — `area/supplier` `db8f1d2`.
- Never commit secrets. Never force-push `main`.
