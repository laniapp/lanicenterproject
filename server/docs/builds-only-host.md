# Linux host: builds-only mode

Applied 2026-08-31. Day-to-day project work is on Windows; this machine is for Flutter/APK builds.

## Live (required for public site)

- `lanicenter-api.service` → `:3010`
- `lanicenter-pos-api.service` → `:3000` (Nest POS sync under `server/pos-api/`)
- Public POS URL: `https://api.lanicenter.com/api/pos/*`
- `cloudflared.service` (api / app / www / sellers / staff …)
- `caddy.service`
- `postgresql@18-main` (as needed by API)

Do **not** disable these again unless production moves off this box — Cloudflare Error 1033 means the tunnel is down.

## Retired (pre-Lani units — do not re-enable)

- `sana-center-api.service` / `sana-center-tunnel.service` — migrated into `lanicenterproject/server/pos-api` as `lanicenter-pos-api`
- `pos-api.lanicenter.com` — **retired**; remove from Cloudflare tunnel + DNS; POS only at `api.lanicenter.com/api/pos`

## Still stopped (builds-only extras)

- `docker.service` / Docker stacks: Chatwoot, mail/webmail, ntfy (start on demand)
- user `lani-center-api.service` (use system `lanicenter-api` only — avoid dual bind on `:3010`)

## Kept for remote work

- Flutter / Android SDK / Gradle (start on demand; `./gradlew --stop` when idle)
- RustDesk / SSH / Tailscale / desktop (RDP)

## Re-enable Docker stacks

```bash
sudo systemctl enable --now docker
# then compose up mail / support / ntfy as needed
```

## After builds

```bash
cd lanicenter/android && ./gradlew --stop
```
