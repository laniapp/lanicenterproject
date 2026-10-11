# Lani Center POS API

NestJS sync API for the supplier **POS** module (`packages/lani_pos`). Runs on `:3000` locally and is proxied only through the main API:

| Public (only) | Upstream |
|---------------|----------|
| `https://api.lanicenter.com/api/pos/*` | `http://127.0.0.1:3000/*` |

**Do not** use or publish `pos-api.lanicenter.com` — that hostname is retired.

## Setup (Linux)

```bash
cd server/pos-api
cp deploy/.env.example deploy/.env   # edit secrets
npm ci
npm run build
sudo ./deploy/scripts/install-autostart.sh
```

Systemd unit: `lanicenter-pos-api.service`

## Flutter POS

Default cloud URL: `https://api.lanicenter.com/api/pos`

## Database

Dedicated PostgreSQL (`lani_center_pos` by default). Never share the marketplace Prisma database.

Schema is created on API boot from SQL files in `db/migrations/` (sorted `*.sql`).
`DatabaseService.runMigrations()` tracks applied files in `schema_migrations`, then
`ensureDefaultAdmin()` seeds `admin1` / `admin1` when `users` is empty.

```bash
# Local Postgres (example — matches deploy/.env.example names)
createdb -U postgres lani_center_pos   # or via docker-compose db service
cd server/pos-api && npm ci && npm run build
./deploy/scripts/start-api.sh          # applies migrations + seeds admin
curl -s http://127.0.0.1:3000/health
```

E6 API smoke (push sale → pull on peer cursor):

```bash
node scripts/e6-sync-smoke.mjs
```
