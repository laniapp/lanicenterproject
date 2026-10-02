# Funnel instrumentation (Top 100 #1–4)

Shipped wiring for Master Plan funnel analytics.

## What landed

| # | Item | Location |
|---|------|----------|
| 1 | Event taxonomy | `docs/FUNNEL_EVENT_TAXONOMY.md` |
| 2 | Shared TS names | `server/src/analytics/funnelTaxonomy.ts` |
| 3 | Prisma `FunnelEvent` | `server/prisma/schema/marketplace.prisma` + migration `20260912180000_funnel_events` |
| 4 | Ingest API | `POST /api/storefront/events` (optional buyer JWT) |
| 5 | Admin summary | `GET /api/platform/funnel/summary?days=7` |
| 6 | Leak report | `GET /api/platform/funnel/leak-report?days=7` |
| 7 | Weekly cron | Sundays 09:00 Baghdad → console + optional webhook |
| 8 | Flutter client | `lanicenter/lib/services/funnel_analytics.dart` |

## Env

```bash
# Optional Slack/Discord/etc webhook for weekly leak report
FUNNEL_LEAK_WEBHOOK_URL=https://hooks.slack.com/services/...
```

## Apply DB

```bash
cd server
npx prisma migrate deploy
# or: npx prisma db push
npx prisma generate
```

## Verify

1. Open buyer app → expect `landing_view` in DB / logs  
2. Tap category → `category_click`  
3. Open PDP → `product_view`  
4. Add to cart → `add_to_cart`  
5. Open checkout → `checkout_start`  
6. Pick payment → `payment_method_select`  
7. Place order → `order_complete`  
8. Platform: `GET /api/platform/funnel/leak-report`

## Attribution query params

Deep links / web URLs may include: `utm_source`, `utm_medium`, `utm_campaign`, `source`, `creator` / `creator_code` / `ref`.
