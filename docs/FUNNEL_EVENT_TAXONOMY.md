# Funnel event taxonomy (Lani Center)

**Sprint:** Top 100 #1–4  
**Canonical names** (snake_case). Clients MUST use these exact `name` values for funnel steps.

## Ordered funnel (leak report)

| # | `name` | When to emit |
|---|--------|----------------|
| 1 | `landing_view` | App open / home first paint / web landing |
| 2 | `category_click` | User taps a category tile or filter |
| 3 | `product_view` | PDP opened |
| 4 | `add_to_cart` | Line added to cart |
| 5 | `checkout_start` | Checkout screen opened |
| 6 | `payment_method_select` | User picks COD / wallet |
| 7 | `order_complete` | Order placed successfully (not merely payment pending) |
| 8 | `reorder_30d` | Buyer places another order within 30 days of a prior complete |

## Common properties (all events)

| Prop | Type | Notes |
|------|------|--------|
| `session_id` | string | Client UUID, stable per install session |
| `source` | string | e.g. `organic`, `ig`, `telegram`, `seller_qr` |
| `utm_source` | string | optional |
| `utm_medium` | string | optional |
| `utm_campaign` | string | optional |
| `creator_code` | string | optional affiliate / creator |
| `seller_id` | string | optional |
| `product_id` | string | optional |
| `category_id` | string | optional |
| `payment_method` | string | COD / FIB / … |
| `locale` | string | `ar` / `ckb` / `en` |
| `platform` | string | android / ios / web / windows / linux |
| `app_version` | string | semver |
| `order_id` | string | on complete / reorder |

## Transport

- **Ingest:** `POST /api/storefront/events` (optional buyer JWT)
- **Body:** `{ "events": [ { "name", "props?", "ts?" } ] }` or single event object
- **Admin:** `GET /api/platform/funnel/summary?days=7`
- **Leak report:** `GET /api/platform/funnel/leak-report?days=7` (+ weekly cron → log / webhook)

## Anti-PII

Do **not** send phone, email, raw search query, tokens, or addresses in `props`.
