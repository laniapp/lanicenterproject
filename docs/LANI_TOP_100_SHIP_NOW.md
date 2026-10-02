# Lani Center — Top 100 Ship-Now

**Status:** Execution backlog (not brainstorm)  
**Aligned to:** `docs/LANI_CENTER_MASTER_PLAN.md`  
**Evidence:** ~53 `@buildwithnico` Instagram **Reels (videos)** → strategy extraction → Master Plan  
**Rule:** Prefer completed-order outcomes over vanity metrics.  
**Progress:** Funnel instrumentation (#1–4) shipped — `docs/FUNNEL_INSTRUMENTATION.md`.  
Lead magnets + OTP + `?next=` (#5–10) shipped — `docs/LEAD_MAGNETS.md`.

Score key: **I**mpact / **C**onfidence / **E**ffort (1–5). Ship high I×C / E first.

---

## P0 — Week 1–2 (Instrument & capture)

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 1 | Define 8-step funnel event taxonomy (landing→reorder) | Analytics | Can’t fix leaks you can’t see | 5 | 5 | 2 |
| 2 | Flutter emit events with `source/utm/creator_code/locale` | Analytics | Attribution starts at client | 5 | 5 | 3 |
| 3 | Node `EventIngest` + daily rollups | Analytics | Single source of truth | 5 | 5 | 3 |
| 4 | Weekly Slack/email “Leak Report” (top 3 drop-offs) | Analytics | Forces action | 5 | 4 | 2 |
| 5 | Lead magnet page `/l/wholesale` AR | Growth | Comment→OTP equivalent | 5 | 4 | 3 |
| 6 | Lead magnet `/l/pay` wallet vs COD AR | Growth | Payment education → checkout | 5 | 4 | 3 |
| 7 | Lead magnet `/l/seller` list-in-24h AR | Growth | Seller flywheel | 5 | 4 | 3 |
| 8 | Phone OTP capture on magnet delivery | Auth | Identity + COD trust | 5 | 5 | 2 |
| 9 | Deep link `?next=` after OTP | Auth | Recover intent | 5 | 5 | 2 |
| 10 | Bio link hub: Buyer / Wholesale / Sell | Growth | One IG destination | 4 | 5 | 1 |
| 11 | Keyword CTA copy packs AR (`جملة`/`دفع`/`تاجر`) | Content | Matches reel physics | 4 | 5 | 1 |
| 12 | CKB variants of 3 magnets (Erbil/Duhok/Sulaymaniyah) | Loc | Kurdistan campaigns | 4 | 4 | 2 |
| 13 | EN diaspora magnet for wholesale | Loc | B2B remote buyers | 3 | 3 | 2 |
| 14 | Log `phone_hash/source/creator_code` on magnet open | Backend | Measure capture | 5 | 5 | 2 |
| 15 | WhatsApp/Telegram 3-message nurture → first order | Growth | Magnets without nurture die | 5 | 4 | 3 |

---

## P0 — Week 2–4 (Convert & trust)

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 16 | Multi-supplier cart sheet: group + subtotals | Cart | Primitive, not bullet | 5 | 5 | 4 |
| 17 | Pre-pay “N suppliers → N deliveries” banner | Cart | Kills surprise abandon | 5 | 5 | 2 |
| 18 | Per-supplier ETA variance on cart | Cart | Expectation setting | 4 | 4 | 3 |
| 19 | Stay-on-site wallet sheet polish (retry/change method) | Pay | Approach A conversion | 5 | 5 | 3 |
| 20 | Wallet logos + IQD amount clarity AR/CKB/EN | Pay | Creators teach clarity | 4 | 5 | 2 |
| 21 | Idempotent payment webhook orchestrator | Pay | Desync = support hell | 5 | 5 | 4 |
| 22 | Admin payment reconcile screen | Ops | Fix stuck orders | 5 | 4 | 3 |
| 23 | COD fraud limits by phone/day | Trust | Iraq COD reality | 5 | 4 | 2 |
| 24 | First COD: address pin on map | Trust | Fake address cut | 4 | 4 | 3 |
| 25 | Seller publish gate (OTP, photos≥3, IQD, zones, returns) | Trust | Catalog quality | 5 | 5 | 3 |
| 26 | Verified Seller badge v1 rules | Trust | Trust compounds | 4 | 4 | 2 |
| 27 | Admin catalog trust queue (image≠title) | Trust | Known Lani pain | 5 | 4 | 3 |
| 28 | Block watermarked stock images on publish | Trust | Looks scammy | 4 | 4 | 3 |
| 29 | Dynamic product OG 1200×630 `#2563EB` + IQD | Share | Distribution as product | 4 | 5 | 3 |
| 30 | `/sitemap.xml` + product JSON-LD | SEO | Organic discovery | 3 | 4 | 2 |
| 31 | Share sheet with tracked creator link | Growth | Seller-led acquisition | 4 | 5 | 2 |
| 32 | Printable seller QR `/p/LC-…` | Growth | Offline→app | 4 | 4 | 2 |
| 33 | Dual retail/wholesale price on PDP | Wholesale | Ladder visibility | 5 | 4 | 3 |
| 34 | MOQ stepper on PDP/cart | Wholesale | Reduce invalid orders | 4 | 5 | 2 |
| 35 | Checkout error telemetry `data-checkout-error` | Analytics | Wallet failure insight | 5 | 5 | 2 |

---

## P0/P1 — Creator CPA (Days 20–45)

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 36 | Creator promo codes + 30-day last-click rules | Partners | No disputes later | 5 | 5 | 3 |
| 37 | Payout only on `order_complete` | Partners | Anti-vanity | 5 | 5 | 2 |
| 38 | 7-day COD clawback job | Partners | Fraud buffer | 5 | 5 | 3 |
| 39 | Creator dashboard: visits→OTP→orders (not likes) | Partners | Honest optimization | 5 | 4 | 4 |
| 40 | Cap monthly affiliate % | Unit econ | Protect margins | 5 | 5 | 1 |
| 41 | Recruit 10 pilot creators with briefing doc | Growth | Start learning | 5 | 4 | 2 |
| 42 | Monthly payout ledger + CSV export | Ops | Trust with creators | 4 | 5 | 2 |
| 43 | Seller invite credit after N fulfilled orders | Growth | Supply-side loop | 4 | 4 | 3 |
| 44 | Buyer referral IQD credit after completed order only | Growth | Same physics | 4 | 4 | 3 |
| 45 | Written attribution policy page AR/CKB | Legal | Reduce drama | 3 | 5 | 1 |

---

## P1 — Product primitives & ladder

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 46 | Extract `MultiSupplierCartSheet` as shared widget | Flutter | Reuse = speed | 4 | 5 | 3 |
| 47 | Extract `PaymentMethodSelector` primitive | Flutter | Same | 4 | 5 | 3 |
| 48 | Extract `OTPAuthGate` primitive | Flutter | Same | 4 | 5 | 2 |
| 49 | RTL checkout golden tests (small Android) | QA | CKB/AR conversion | 5 | 4 | 3 |
| 50 | OrderSplitter: 1 checkout → N sub-orders | Node | Core OS claim | 5 | 5 | 4 |
| 51 | Buyer tier engine Guest→Verified→Wholesale L1/L2 | Backend | Explicit ladder | 4 | 4 | 4 |
| 52 | Wholesale unlock criteria UI (not “DM for price”) | UX | Trust + conversion | 5 | 4 | 3 |
| 53 | Starter-kit bundle SKU type (1 vertical) | Catalog | Ascension offer | 4 | 3 | 4 |
| 54 | Market Plus / free-shipping threshold nudge | Monetize | Recurring $ | 4 | 3 | 3 |
| 55 | Supplier boost slot (paid placement) | Monetize | Seller willingness | 4 | 3 | 4 |
| 56 | Reorder / buy-again for wholesale | Retain | LTV | 5 | 4 | 3 |
| 57 | Split-order timeline on Orders screen | UX | Multi-supplier clarity | 4 | 4 | 3 |
| 58 | Wallet vs COD recommender by order size | UX | “>500k IQD” content | 3 | 3 | 3 |
| 59 | Session recovery after wallet interrupt | Pay | Drop-off killer | 5 | 4 | 3 |
| 60 | `CreatorDeepLinkHandler` for app + web | Growth | Close the loop | 5 | 5 | 2 |

---

## P1 — Content & GTM engine

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 61 | Weekly content calendar (≥5 short vids) | Content | Distribution | 4 | 5 | 2 |
| 62 | Reel: “3 mistakes buying bulk on IG” → `جملة` | Content | Numbered anxiety | 5 | 5 | 1 |
| 63 | Reel: COD vs FastPay demo (on-site QR) | Content | Product as demo | 5 | 5 | 1 |
| 64 | Reel: List products in 24h → `تاجر` | Content | Seller capture | 4 | 5 | 1 |
| 65 | Reel: Why cart splits deliveries | Content | Expectation education | 4 | 5 | 1 |
| 66 | Reel: Spot fake wholesale accounts | Content | Trust wedge | 4 | 4 | 1 |
| 67 | Telegram mirror of all hooks | Channel | Iraq usage | 4 | 4 | 1 |
| 68 | Governorate SEO landing (Baghdad first) | SEO | Local intent | 3 | 3 | 2 |
| 69 | Category SEO pages (top 10 cats) | SEO | Long-term | 3 | 3 | 2 |
| 70 | Closed-test review ask after completed order | Play | Ratings | 4 | 5 | 1 |
| 71 | Hard date for Play open (Day 90) | Launch | Focus | 5 | 4 | 1 |
| 72 | A/B hero: trust vs savings | Experiment | Message-market fit | 3 | 3 | 2 |
| 73 | Retarget magnet openers only after events live | Paid | Don’t burn cash early | 4 | 5 | 2 |
| 74 | Seller WhatsApp catalog export | Growth | Meet sellers where they are | 4 | 3 | 3 |
| 75 | Positioning line locked in all creatives | Brand | Consistency | 4 | 5 | 1 |

---

## P1/P2 — Ops, legal, compound

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 76 | AR/CKB ToS + privacy + returns at checkout assent | Legal | Compliance | 5 | 5 | 2 |
| 77 | Refund reason taxonomy | Ops | Fraud + product learnings | 3 | 4 | 2 |
| 78 | Fulfillment-rate badge inputs (30d) | Trust | Verified seller data | 4 | 4 | 3 |
| 79 | Support macros for multi-supplier ETA questions | Ops | Ticket deflection | 3 | 5 | 1 |
| 80 | Admin “stuck payment” runbook | Ops | Reduce founder firefighting | 4 | 5 | 1 |
| 81 | Kill vanity channels monthly (signup≠order) | Growth | Discipline | 5 | 5 | 1 |
| 82 | LTV by payment method report | Analytics | Wallet push decisions | 4 | 4 | 2 |
| 83 | Creator dispute rate KPI on scoreboard | KPI | Program health | 3 | 5 | 1 |
| 84 | Catalog trust queue age SLO | KPI | Quality pressure | 4 | 4 | 1 |
| 85 | Seller digital playbook (photo standards) paywalled | Monetize | Compound ladder | 3 | 3 | 3 |
| 86 | IQD pricing calculator for suppliers | Seller tools | Listing quality | 3 | 3 | 3 |
| 87 | Vertical kit: restaurant supplies first | Catalog | Niche down | 4 | 3 | 4 |
| 88 | Performance supplier tier (visibility for low refunds) | Monetize | Quality flywheel | 4 | 3 | 4 |
| 89 | Embedding/OCR assist for image-title mismatch | Trust | Scale QA | 3 | 2 | 5 |
| 90 | Public seller API stubs (optional Day 90+) | Platform | B2B integrations | 2 | 2 | 4 |

---

## P0 hygiene / non-negotiables

| # | Idea | Area | Why now | I | C | E |
|---|------|------|---------|---|---|---|
| 91 | Never pay creators on installs | Policy | Unit economy | 5 | 5 | 1 |
| 92 | Keep Approach A on-site wallet (no top-level redirect) | Pay | Conversion | 5 | 5 | 1 |
| 93 | Phone OTP as identity for COD + capture | Auth | Iraq reality | 5 | 5 | 1 |
| 94 | Ocean blue `#2563EB` on all OG/share | Brand | Recognition | 3 | 5 | 1 |
| 95 | Measure OTP→order weekly in founder review | Ritual | Master Plan DoD | 5 | 5 | 1 |
| 96 | Fix OTP drop-off before paid ads | Funnel | CAC discipline | 5 | 5 | 2 |
| 97 | Seed closed-test with real suppliers (not only buyers) | Supply | Empty marketplace death | 5 | 5 | 2 |
| 98 | Document RACI for analytics/growth/ops | Org | Speed | 3 | 4 | 1 |
| 99 | Translate every “dev reel” idea into commerce outcome before build | Process | Avoid wrong ICP | 5 | 5 | 1 |
| 100 | Definition of done: dashboard + 3 magnets + 10 creator codes + split UI + trust queue | DoD | Master Plan §14 | 5 | 5 | 1 |

---

## Suggested 14-day sprint (pick 12)

1. Events taxonomy + Flutter emit (#1–2)  
2. EventIngest + leak report (#3–4)  
3. Three AR magnets + OTP + deep link (#5–9)  
4. Multi-supplier pre-pay banner (#17)  
5. Wallet sheet retry + error telemetry (#19, #35)  
6. Seller publish gate v1 (#25)  
7. Creator code rules + clawback stub (#36–38)  
8. Content: 5 reels using #62–66  

---

## Where the other ~1M ideas live

- Full combinatorial bank: `tools/buildwithnico_research/data/out/LANI_IDEAS_MEGA.csv`  
- Preview: `docs/LANI_IDEAS_MEGA.md`  
- Master strategy: `docs/LANI_CENTER_MASTER_PLAN.md`  

**Do not build the million.** Filter → score → ship the hundred.
