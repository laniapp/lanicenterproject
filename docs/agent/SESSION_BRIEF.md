# Session brief (rolling)

- **main:** full match of server/buyer/supplier/admin (login chrome, dock, trackInventory, CamScanner KYC). SHA updated after KYC private link fix.
- **area/server:** signed `/api/kyc-private/*` must open in a browser tab (was blank 404 from hostSurface).
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- **Stock:** `Product.trackInventory` — Mode A qty, Mode B status-only. Migration `20261031020000_product_track_inventory`.
- Never commit secrets. Never force-push `main`.
