# Free capacity (no paid services)

Ways to serve more users on one machine / Cloudflare Free.

## 1. Prep this PC

```bash
cd server && bash scripts/free-capacity-prep.sh
```

Stops leftover **Gradle** build daemons so RAM is free for the API.

## 2. Run the API with PM2 cluster (multi-core)

```bash
cd server
npm install -g pm2   # once
npm run build
npm run start:pm2
pm2 status
pm2 logs lanicenter-api
```

- Default **4** workers (`PM2_INSTANCES=4`) — good with Neon’s small pool.
- On a dedicated self-hosted Postgres box you can use `PM2_INSTANCES=max`.
- Cron jobs (settlement, dropship, security audit) run **only on worker 0**.

Stop / restart:

```bash
npm run stop:pm2
npm run reload:pm2
```

## 3. Cloudflare Free (CDN)

1. Add the domain to Cloudflare.
2. Orange-cloud (proxy) the API / app host.
3. This stack already sets `Cache-Control` + `s-maxage` on:
   - APK / release files
   - `/api/translations`
   - public storefront categories / product list / product detail (short TTL)

CDN caches those so fewer hits reach Node.

## 4. What we enabled in code

| Feature | Flag / default |
|--------|----------------|
| Gzip compression | on |
| Public GET memory cache | `PUBLIC_GET_CACHE=1` (default) |
| Storefront org id cache | 5 minutes |
| PM2 cluster | `ecosystem.config.cjs` |

Disable memory cache if debugging:

```bash
PUBLIC_GET_CACHE=0
```

## 5. Keep expensive AI off the hot path

Shopper search stays local. Catalog Gemini uses local g4f (`localhost:1337`) — leave `GEMINI_ENABLED=0` on a busy public API if the proxy is slow.

## 6. Smoke load (free)

```bash
npx autocannon -c 40 -d 15 http://127.0.0.1:3000/api/health
npx autocannon -c 20 -d 15 'http://127.0.0.1:3000/api/storefront/categories'
```

Compare before/after PM2 + cache (`X-Cache: HIT` on categories).
