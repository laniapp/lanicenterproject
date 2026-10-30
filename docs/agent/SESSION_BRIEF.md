# Session brief (rolling)

- **Linux 2026-10-30 KYC 403:** `area/server` @ `54296a5` — `operatorCanReview` uses `PlatformOperator` (Forgejo + github-backup). Live `/opt` restarted with same fix; KYC list 200 for OWNER.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server` (SSH as **root** from this Mac; `shankar` Tailscale SSH still blocked).
- Primary git: Forgejo `origin`, then `github-backup`.
- **Full-match:** all areas merged into `main` this turn (buyer phone verify + Ocean PFP, supplier/admin KYC fixes, economy stack). Fast-forward every `area/*` from `main` after pull.
- **Linux:** checkout/pull `main` under `/opt/lanicenter/repo` (or linked tree), run Prisma migrate `20261030020000_buyer_phone_verified`, restart API.
- **AI cheap path:** MWAPI 2-tier; skip chat dialect AI (`AI_CHAT_DIALECT_NORMALIZE=0`); response cache.
- **Google Sign-In:** release-signed APK for phone; debug needs Firebase SHA-1 `12:EA:56:0B:E9:F4:27:4F:E4:F1:27:D2:82:E8:81:CC:E6:A8:23:A6`.
- Never commit `secrets/` / `key.properties` / `MWAPI_API_KEY`. Never force-push `main`.
