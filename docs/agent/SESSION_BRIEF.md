# Session brief (rolling)

- **area/server:** `db053c9` — assistant adds the named product to this buyer's cart and returns product, cart, and order cards. Live on the API.
- **area/buyer:** chat shows those cards and opens checkout after a buy.
- **Full-match:** `main` is behind both area branches. Fast-forward only after a real merge.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- Never commit secrets. Never force-push `main`.
