# Session brief (rolling)

- **area/server:** shopping chat keeps 20 turns, answers greetings and “what can you do” without a product card, and searches the catalog only when the buyer is shopping.
- **Full-match:** `main` includes buyer phone trust, 30-day deletion, photo search, Plus/Pro, admin and supplier network fixes. Fast-forward every `area/*` after pull. Buyer and server have moved past that tip on their own branches.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter` (classic keys, Tailscale SSH off).
- **Plans:** Free AI 8/day. Plus 80/day and photo search. Pro 200/day (`pro_30`).
- **Deletion:** 30 days, type DELETE, login can cancel. Migration `20261030180000_buyer_deletion_grace`.
- Never commit secrets. Never force-push `main`.
