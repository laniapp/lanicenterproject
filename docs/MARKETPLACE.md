# Lani marketplace cookbook (phases 0–17)

Feature reference for Alibaba / AliExpress / Amazon / eBay patterns — **Lani-branded only**.  
**Forever excluded:** supplier↔customer chat / messenger / “Message seller”. Use RFQ + inquiry tickets and Help Center.

## Status endpoint

`GET /api/storefront/marketplace/status` — phase readiness flags (`chatDisabled: true`).

## Phase map → APIs

| Phase | Focus | Key routes |
|-------|--------|------------|
| 0 | Schema, product merch, supplier profile, metrics | Product fields; settings public bio; `POST /api/admin/marketplace/recompute-metrics` |
| 1 | Buyer chrome | `GET /api/storefront/chrome` |
| 2 | Deals & coupons | `GET /api/storefront/deals` + seller coupons |
| 3 | Search & facets | `GET /api/storefront/marketplace/search`, `POST …/image-search` |
| 4 | Supplier directory | `GET /api/storefront/suppliers`, save/unsave |
| 5 | PDP + trust | Product public fields; `GET …/order-protection` |
| 6 | Reviews & reco | `GET …/products/:id/review-topics`, `GET …/reco-rail`, `POST …/recent-views`, `GET …/products/:id/offers` |
| 7 | RFQ / inquiry | `POST …/inquiries`, `POST …/rfqs`, seller inbox `/api/inquiries`, `/api/rfqs/*` |
| 8 | Samples / live / refurbished | `POST …/sample-request`, `GET …/live-sessions`, `GET …/refurbished/eligibility` |
| 9 | Logistics & payments | `POST …/shipping-quote`, `GET …/orders/:id/tracking`, seller shipping zones |
| 10 | Loyalty & growth | `GET …/loyalty`, earn-preview, referral, price-alerts, compare |
| 11 | Seller ops deep | `/api/marketplace/analytics/summary`, bulk-import-template |
| 12 | AI assist (not chat) | `POST …/ai-guided-sourcing`, existing `ai-search` |
| 13 | Hardening | Feature flags, RTL/i18n, docs |
| 14 | Verticals | `GET …/vertical-pack?vertical=` |
| 15 | Driver ops | `GET /api/driver/shift-stub` |
| 16 | Fintech | `GET …/fintech-offers` |
| 17 | Community | Product Q&A, creator storefront, wishlist share |

## Surfaces

- Buyer web: `/`, `/marketplace.html`
- Buyer Flutter: `lanicenter/` (deals, live rail, RFQ, image search, compare, reco, loyalty, shipping quote, locale sheet, Send inquiry)
- Seller web: Inquiries, RFQs, Shipping zones, product merchandising fields
- Platform: `POST /api/platform/suppliers/:id/flags`, feature-flags

## Names

Use **Lani Choice**, **Lani Deals**, **Lani Refurbished** — never clone third-party program trademarks.
