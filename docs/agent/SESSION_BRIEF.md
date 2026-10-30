# Session brief (rolling)

- **Buyer phone trust:** `area/buyer` `c47b91f` (keyboard sheets, seller label, Google error toast, PFP cache, 30-day delete UI, camera image search + Plus prompt). `area/server` `2ae2946` (deletion grace + migrate `20261030180000`, AI free 8 / Plus 80, image search no longer returns fake top sellers). Not merged to `main` yet.
- **Full-match tip:** all areas → `main` (this turn). Fast-forward every `area/*` from `main` after pull.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`.
- **SSH fixed:** Tailscale SSH **off** (`RunSSH=false`); classic OpenSSH + Mac `~/.ssh/id_ed25519` → `ssh lanicenter`. Never re-enable Tailscale SSH. Linux `/opt/lanicenter/repo` `origin` = Forgejo bare (not GitHub HTTPS).
- Primary git: Forgejo `origin`, then `github-backup`.
- **AI cheap path:** local intents ($0); chat Haiku (`AI_CHAT_TASK=fast`); history 4; no false catalog search; dialect AI off; localize skip when trilingual.
- **KYC:** platform operator review 403 fixed; send-back `fixIssues`; admin A4 dossier PDF; supplier tappable flagged phone + send-back UX.
- **Network toast deep-fix (کێشەی تۆڕ):** Dio retry + longer connect timeout; stop mapping cancel/generic `unknown` to `err_network`. `area/supplier` `d4f4dc5`/`cd43b3f` · `area/buyer` `33964e8` · `area/admin` `bddfda6`/`fe7677b`.
- **Phone USB install (BKQ):** buyer `1.0.136+1789711400`, supplier `1.0.47+52`, admin `1.0.44+49`. Supplier/admin were debug-signed → reinstalled release (upload key). POS not rebuilt.
- **Google Sign-In:** release-signed APK for phone; debug Firebase SHA-1 `12:EA:56:0B:E9:F4:27:4F:E4:F1:27:D2:82:E8:81:CC:E6:A8:23:A6`.
- Never commit `secrets/` / `key.properties` / `MWAPI_API_KEY`. Never force-push `main`.
