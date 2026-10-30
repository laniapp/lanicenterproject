# Session brief (rolling)

- **Branch tip everywhere:** `4bffe4c` on `main` + all `area/*` (Forgejo `origin` + `github-backup`).
- **Live API:** redeployed `/opt/lanicenter/server` from `area/server@4bffe4c`. KYC signed links return JPEG 200 (incl. browser `Sec-Fetch-Dest: document`).
- **Fix in tip:** restore `isDropship` on checkout lines so `tsc` builds after Mode A/B stock change.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- **Stock:** `Product.trackInventory` — Mode A qty, Mode B status-only. Migration `20261031020000_product_track_inventory`.
- Never commit secrets. Never force-push `main`.
