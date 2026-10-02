# Self-hosted push (ntfy) — skip Firebase FCM

Free alternative to Firebase for Lani buyer + supplier alerts.

## Run ntfy on your server

```bash
cd server
docker compose -f docker-compose.ntfy.yml up -d
```

Listens on `http://127.0.0.1:2586`.

**Public URL (already wired):** apps use  
`https://api.lanicenter.com/ntfy`  
(Express proxies `/ntfy/*` → local ntfy; no extra paid service).

Optional DNS `ntfy.lanicenter.com` may be added to the Cloudflare Tunnel; path proxy works regardless.

## `.env`

```bash
NTFY_ENABLED=1
NTFY_BASE_URL=http://127.0.0.1:2586
NTFY_PUBLIC_URL=https://api.lanicenter.com/ntfy
NTFY_TOKEN=
NTFY_FALLBACK_FCM=0
```

`NTFY_FALLBACK_FCM` removed — Firebase FCM is not used.

## How it works

1. API publishes to topic `lani-b-{buyerId}` / `lani-s-{staffId}`.
2. Apps GET `/api/storefront/push-config` or `/api/auth/push-config`, then subscribe to `sseUrl`.
3. Foreground/background (while process alive): local notification.
4. For closed-app reliability without FCM: also subscribe the same topic in the **ntfy Android app** (optional).

## Test

```bash
curl -d "hello" http://127.0.0.1:2586/lani-test
# open http://127.0.0.1:2586/lani-test in browser
```
