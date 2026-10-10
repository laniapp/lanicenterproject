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
