# Lani Center — Master Plan

**Version:** 1.0  
**Date:** 2026-09-12  
**Status:** Working strategic + execution plan  
**Evidence base:**
- 50 scraped `@buildwithnico` reels (captions + engagement) + Cursor strategy extraction  
- Fallback creator/agency monetization corpus (digital products, retainers, rev-share)  
- Current Lani stack: Flutter (buyer/supplier/admin) + Node.js API, IQD, COD + local wallets, multi-supplier cart, AR/CKB/EN, Play closed testing, web storefront  

**Related artifacts:**
- `docs/LANI_TOP_100_SHIP_NOW.md` — execution backlog (start here)
- `docs/FUNNEL_INSTRUMENTATION.md` — funnel events #1–4
- `docs/LEAD_MAGNETS.md` — lead magnets #5–10
- `docs/LANI_IDEAS_MEGA.md` + `tools/buildwithnico_research/data/out/LANI_IDEAS_MEGA.csv` — ~1M idea bank
- `tools/buildwithnico_research/data/out/lani_center_improvements_ALLCAPTIONS_20260912_111124.md`
- `tools/buildwithnico_research/data/out/lani_center_improvements_FALLBACK_20260911_212609.md`
- `tools/buildwithnico_research/data/out/strategies_aggregate.json` / `strategy_*.json`

---

## 0. One-page brief

| | |
|--|--|
| **North star** | Become **Iraq’s wholesale operating system with a retail acquisition surface** — not “another shopping app.” |
| **Positioning** | *Iraq’s multi-supplier wholesale cart — pay COD or wallet, one checkout, Arabic / Kurdish / English.* |
| **Transferable creator physics** | Numbered anxiety hooks → keyword/OTP capture → proof of shipped value → pay partners only on verified outcomes → compound via retainers/tiers, not one-off PDFs. |
| **What we refuse** | Paying creators for likes/installs; hiding wholesale behind “contact us”; vanity growth without order completion; redirect-away wallet flows that kill conversion. |
| **90-day outcome** | Instrumented funnel; 3 lead magnets live; CPA creator pilots paying on completed orders; measurable lift in OTP → order; multi-supplier cart & payments treated as hardened **primitives**. |
| **Brand** | Ocean blue `#2563EB`; trust + IQD clarity on every share surface. |

---

## 1. Strategic diagnosis

### 1.1 What `@buildwithnico`-style funnels actually optimize for

From 50 indexed reels + strategy extraction, the repeating machine is:

1. **High-anxiety hook** (“don’t launch until…”, “emails in spam”, “3 things before…”)  
2. **Numbered micro-promise** (curiosity gap; tip #1 in caption, rest gated)  
3. **Engagement gate** (comment keyword / DM) → asset delivery  
4. **Proof > theory** (shipped demos, checkable claims)  
5. **Ascension** (free checklist → paid template/course → retainer / white-label / rev-share)  
6. **Distribution as product** (OG images, sitemaps, share previews, “look professional”)  

### 1.2 What maps to Lani (and what does not)

| Creator pattern | Lani translation | Do NOT copy blindly |
|-----------------|------------------|---------------------|
| Comment → DM asset | WhatsApp / Telegram / deep link → OTP → checklist | Generic ChatGPT prompt packs |
| Numbered lists | “3 things before wholesale order” content + UI | Empty listicles without product CTA |
| Pay for activation | Creator CPA on **completed order** (+ COD clawback) | Pay on installs / reach |
| Component libraries | Harden `MultiSupplierCart`, payments, OTP as primitives | Over-engineer for #vibecoding audience only |
| OG / sitemap / Lighthouse | Dynamic product OG, SEO category pages, share sheets | SEO theater without checkout conversion |
| Retainers / rev-share | Supplier boosts, Market Plus, capped affiliates | Uncapped rev-share on thin margins |
| Niche down | Vertical catalogs + bundles | “Everything marketplace” brand mush |

### 1.3 Current Lani advantages (keep)

- Multi-supplier cart + IQD pricing  
- Stay-on-site wallet checkout (FIB, FastPay, ZainCash, SuperQi, AsiaPay) + COD  
- Phone OTP / JWT auth  
- AR / CKB / EN surfaces  
- Web + app parity path; Play closed testing + deeplinks  
- Existing chrome: deals, Market Plus hooks, supplier tools  

### 1.4 Current Lani gaps (close)

- Funnel not instrumented end-to-end (landing → OTP → ATC → pay → reorder)  
- No comment-equivalent **capture loops** with lead magnets  
- Creator / affiliate economics not productized (or vanity-risk)  
- Catalog trust debt (image/title mismatches, watermarked stock)  
- Multi-supplier surprise and payment failure recovery still “ops pain,” not “product demo”  
- Wholesale ladder (guest → verified → wholesale L1/L2) not explicit in UI  

---

## 2. Vision, mission, principles

### Vision (3 years)
Lani is the default way Iraqi traders and retail buyers discover, compare, and checkout across many suppliers — with local wallets, COD trust, and bilingual/trilingual professionalism that Instagram DMs cannot match.

### Mission (12 months)
Ship the **marketplace OS primitives** (cart split, payments, attribution, verification) and the **growth loops** (lead magnets, CPA creators, seller flywheel) so that GMV growth is driven by **completed orders and repeat purchase**, not installs.

### Operating principles

1. **Pay for IQD, not vibes** — partners earn on verified completed orders.  
2. **Content is the demo** — every reel/TikTok shows a real Lani surface (checkout, cart split, wallet QR).  
3. **Primitives > features** — cart, OTP, payments, attribution must be reusable and battle-tested.  
4. **Trust compounds** — verification, returns clarity, image truth, SLA badges beat viral hacks.  
5. **Iraq-first locales** — AR primary, CKB for Kurdistan campaigns, EN for diaspora B2B.  
6. **Measure leaks weekly** — if you can’t see the drop-off, you can’t fix it.  

---

## 3. Six strategic pillars

```
┌─────────────────────────────────────────────────────────────┐
│  P1 INSTRUMENT   →   P2 TRUST      →   P3 CONVERT           │
│  (see every leak)    (gates/SLA)       (cart/pay/OTP)       │
├─────────────────────────────────────────────────────────────┤
│  P4 CAPTURE      →   P5 PARTNERS   →   P6 COMPOUND          │
│  (lead magnets)      (CPA/sellers)     (tiers/Plus/boosts)  │
└─────────────────────────────────────────────────────────────┘
```

### P1 — Instrument the funnel
Event schema (Node + Flutter / PostHog or Firebase):

`landing_view → category_click → product_view → add_to_cart → checkout_start → payment_method_select → order_complete → reorder_30d`

Attach: `source`, `utm_*`, `creator_code`, `seller_id`, `payment_method`, `locale`.

**Deliverable:** Weekly “Leak Report” (top 3 steps losing >40% of sessions).

### P2 — Trust infrastructure
- Seller publish gate: phone OTP, return policy, delivery zones, ≥3 photos, IQD price  
- Buyer COD gate: verified phone + address pin  
- Catalog QA: flag image/title mismatch; reject watermarked stock  
- Verified Seller badge with measurable criteria (fulfillment rate, refund rate)

### P3 — Convert (checkout as the product)
- Explicit multi-supplier split UI before pay (“3 suppliers → 3 deliveries”)  
- Stay-on-site wallet sheet: logos, status poll, retry, change method, AR/CKB/EN copy  
- Idempotent payment orchestrator + order state machine  
- Wholesale MOQ stepper + retail/wholesale badges on PDP

### P4 — Capture loops (comment → OTP equivalent)
Three gated assets (AR/CKB/EN):

| Keyword | Asset | Next step |
|---------|--------|-----------|
| `جملة` / `wholesale` | Multi-supplier cart + MOQ guide | OTP → deep link |
| `دفع` / `pay` | Wallet vs COD comparison | OTP → checkout education |
| `تاجر` / `seller` | List-in-24h checklist | Seller pre-register |

Node: `/api/lead-magnets/:slug` logging `phone_hash`, `source`, `creator_code`.  
Nurture: 3-message WhatsApp/Telegram sequence → first-order incentive.

### P5 — Partners (performance only)
- Creator CPA: payout on **first completed order**, 7-day COD clawback  
- Seller referral: invite seller → credit after N fulfilled orders  
- Cap affiliate %; never uncapped rev-share on thin marketplace margins  
- Creator dashboard: visits → OTP → orders (not likes)

### P6 — Compound economics
Buyer ladder: Guest → Verified → Wholesale L1 → Wholesale L2 → Account  
Supplier ladder: Free listing → Boost → Performance tier  
Platform: Market Plus / free-shipping threshold / wholesale starter kits  
Digital SKUs for **suppliers** (photo standards, IQD pricing calculator, listing playbook)

---

## 4. Product architecture (Flutter + Node)

### 4.1 Flutter primitives (buyer / supplier / admin)

| Primitive | Purpose | Success signal |
|-----------|---------|----------------|
| `MultiSupplierCartSheet` | Group by seller, subtotals, ETA variance | Lower checkout abandon after multi-seller carts |
| `PaymentMethodSelector` | COD vs wallets, clear IQD amounts | Higher wallet completion; fewer support tickets |
| `OTPAuthGate` | Phone-first JWT, session recovery, `?next=` | OTP complete rate ≥25% of landing |
| `RTLCheckoutFlow` | AR/CKB small-screen golden paths | No layout bugs on top Android devices |
| `CreatorDeepLinkHandler` | `lanicenter://` + https UTMs | Attribution attach rate measurable |
| `ShareCard` | OG-aligned share with tracked link | Share → install/open tracked |

### 4.2 Node services

| Service | Responsibility |
|---------|----------------|
| `EventIngest` | Funnel events, nightly leak report |
| `BuyerTierEngine` | Tier evaluation at cart recalc; audit log |
| `OrderSplitter` | One checkout → N supplier sub-orders + ledger |
| `PaymentOrchestrator` | Idempotent webhooks; reconcile admin tools |
| `CreatorAttributionService` | 30-day last-click code + UTM; clawbacks |
| `LeadMagnetService` | Asset delivery + capture logging |
| `SellerVerification` | Publish gates + badge criteria |
| `CatalogTrust` | Image/title QA flags for admin queue |

### 4.3 Web storefront (Approach A)

- Keep auth-gated cart/checkout/wishlist/orders; browse public  
- Stay-on-site pending payment sheet (no top-level FIB/Zain redirect)  
- Dynamic OG per product/seller (`1200×630`, `#2563EB`, IQD price)  
- `/sitemap.xml`, product JSON-LD, category + governorate SEO pages  
- Footer / chrome already Stripe-like — keep conversion clarity  

### 4.4 Data model extensions (conceptual)

```
Buyer: tier, phone_verified, creator_first_touch, locale
Sku: retail_iqd, wholesale_tiers[], moq, case_pack, stock_status
Order: creator_code, attribution_window, payment_rail, split_children[]
Creator: code, payout_rules, clawback_policy
LeadMagnet: slug, locale, delivery_channel, conversions
Supplier: verification_status, fulfillment_rate_30d, boost_tier
```

---

## 5. Growth & GTM system

### 5.1 Positioning lines (use consistently)

- **Primary:** Iraq’s multi-supplier wholesale cart — COD or wallet, one checkout.  
- **Trust:** Verified suppliers. Clear payments. No WhatsApp chaos.  
- **Efficiency:** Many suppliers. One cart. Zero guesswork.

### 5.2 Content engine (12-week pillars)

| Pillar | Hook examples | CTA |
|--------|---------------|-----|
| Wholesale education | “3 mistakes buying bulk on Instagram” | `جملة` |
| Payments | “COD vs FastPay when order > 500k IQD” | App / checkout |
| Seller growth | “List products in 24 hours” | `تاجر` |
| Trust | “Spot fake wholesale accounts” | Verified badge |
| Multi-supplier | “Why your cart splits deliveries” | Feature demo |

Cadence: ≥5 short videos/week + Telegram mirror. Content **is** the product demo (wallet QR, cart split, OTP).

### 5.3 Acquisition channels (priority order)

1. **Seller-led** — share QR `/p/LC-…`, printable cards, WhatsApp catalog export  
2. **Creator CPA** — pilots first (10), then scale; dashboard or nothing  
3. **Lead magnets** — IG/TikTok/Telegram keyword automation  
4. **Referral** — buyer invites → IQD credit after **paid/completed** order only  
5. **Play closed test → open** — hard open date; seed reviews from verified buyers  
6. **Paid** — only after instrumentation; retarget abandoners / magnet openers  

### 5.4 Localization matrix

| Locale | Priority | Use |
|--------|----------|-----|
| AR | P0 | Default UI, hooks, support |
| CKB | P0 for Kurdistan campaigns | Erbil/Duhok/Suleymania creatives |
| EN | P1 | Diaspora B2B, partner docs |

---

## 6. Monetization master ladder

```
Free browse / deals
    → Market Plus / free-shipping threshold
        → Wholesale unlock (MOQ visible)
            → Wholesale starter kits (bundles)
                → Supplier boost / performance placement
                    → Creator affiliate (capped)
                        → Seller digital playbooks (in-app)
```

**Unit-economy rules**
- Affiliate/creator % **capped monthly**; clawback on COD cancel/refund  
- Never pay on installs  
- Prefer recurring (Plus, boosts) over one-off PDFs  
- Supplier performance tier: extra visibility only when refund/cancel rates stay healthy  

---

## 7. Trust, risk & compliance

| Risk | Mitigation |
|------|------------|
| Vanity creator payouts | CPA on completed order + 7-day COD clawback |
| COD fraud | OTP, order limits, address pin, payout delay |
| Multi-supplier surprise | Explicit split UI + ETAs before pay |
| Payment desync | Idempotent orchestrator + admin reconcile |
| RTL/CKB bugs | Golden tests + device lab |
| Wrong ICP (dev-only tactics) | Translate hooks to commerce outcomes |
| Lead magnets without nurture | 3-message sequence → first order |
| Catalog trust debt | QA queue; block mismatch; no watermarked stock |
| Attribution disputes | Written 30-day last-click rules + dashboard |
| Legal gap | AR/CKB ToS, privacy, returns on web + checkout assent |

---

## 8. KPIs & scoreboard

### North-star metrics
- **Activated buyer:** ≥1 completed order within 7 days of OTP  
- **Activated supplier:** ≥1 SKU live + ≥1 fulfilled order within 14 days  
- **30-day kept GMV:** cohort still transacting days 31–60  
- **Creator-attributed new buyers:** target ≥15% by day 90  

### Funnel targets (60 days)

| Step | Target |
|------|--------|
| Landing → OTP complete | ≥25% |
| OTP → first product view | ≥70% |
| ATC → checkout start | ≥55% |
| Checkout → order complete | ≥40% (wallet > COD) |
| CAC : first-order gross margin | < 1.0 |

### Operational SLOs
- Wallet webhook success / reconcile lag  
- Multi-supplier checkout error rate (`data-checkout-error`)  
- Catalog trust queue age (days)  
- Creator payout dispute rate  

---

## 9. Organization & ownership (RACI sketch)

| Workstream | Eng (Flutter) | Eng (Node) | Growth | Ops/Support | Founder |
|------------|---------------|------------|--------|-------------|---------|
| Funnel analytics | R | R | C | I | A |
| Lead magnets | C | R | R | C | A |
| Creator CPA | C | R | R | C | A |
| Cart / payments primitives | R | R | I | C | A |
| Seller verification | C | R | I | R | A |
| Catalog QA | C | C | I | R | A |
| Content engine | I | I | R | C | A |
| Play launch | R | C | R | C | A |

R = Responsible, A = Accountable, C = Consulted, I = Informed

---

## 10. Roadmap — 30 / 60 / 90 / 180 days

### Days 0–30 — Instrument & capture
**Theme:** See leaks; ship 3 magnets; don’t scale spend yet.

| Week | Flutter | Node | Growth / Ops |
|------|---------|------|--------------|
| 1 | 8 funnel events; deep links | Event API + leak report | Draft 3 magnets AR/CKB/EN |
| 2 | OTP drop-off fixes; `?next=` | Promo codes + attribution stub | Bio link page (Buyer / Wholesale / Sell) |
| 3 | Multi-supplier copy + RTL QA | OG tags + sitemap + JSON-LD | Recruit closed-test creators/sellers |
| 4 | Share sheet tracked | COD cancel → clawback hook | Keyword campaign #1 `جملة` |

**Exit:** Step-level dashboard live; ≥1 magnet ≥15% → OTP; ≥100 closed-test orders.

### Days 31–60 — Convert & partner
**Theme:** Harden checkout; run 10 CPA pilots.

| Week | Flutter | Node | Growth / Ops |
|------|---------|------|--------------|
| 5 | Cart sheet polish; MOQ UI | Order splitter + wallet idempotency | CPA program docs + 10 pilots |
| 6 | Seller onboarding checklist | Seller verification workflow | 5 reels/week + Telegram |
| 7 | Pre-purchase checklist pushes | Creator dashboard v1 (orders) | A/B hero: trust vs savings |
| 8 | Play assets QA | COD fraud limits by phone | 50 suppliers / 1k buyers in test |

**Exit:** Checkout→order ≥35%; 3 creators ≥20 attributed orders each; seller NPS baseline.

### Days 61–90 — Scale & open
**Theme:** Open Play; automate payouts; retarget only.

| Week | Flutter | Node | Growth / Ops |
|------|---------|------|--------------|
| 9 | Primitives docs for speed | Public seller API stubs (optional) | Macro CPA negotiations |
| 10 | Reorder / buy-again wholesale | LTV by payment method | Open Play + Iraq tech press |
| 11 | In-app referral credits | Monthly creator payouts | Paid retarget abandoners |
| 12 | Web landing performance | Category/governorate SEO | Kill channels with signup≠order |

**Exit:** ≥20% funnel lift vs Day 0; creators ≥15% new buyers; Play open; repeat rate measurable.

### Days 91–180 — Compound
- Wholesale L2 + account-buyer contracts (pilot cities)  
- Supplier boost / performance tiers live  
- Vertical starter kits (restaurant, construction, pharmacy — pick 1 first)  
- Seller digital playbooks paywalled in supplier app  
- Expand CKB campaigns; governorate SEO depth  
- Catalog trust automation (embedding/OCR assist for mismatches)  

---

## 11. Engineering backlog (epics → first tickets)

### Epic A — Analytics & attribution
- [ ] Define event taxonomy doc + TypeScript types  
- [ ] Flutter: emit 8 funnel events with common props  
- [ ] Node: ingest + BigQuery/Postgres rollups  
- [ ] Slack/email weekly leak report  
- [ ] `CreatorAttributionService` + admin UI  

### Epic B — Lead magnets & deep links
- [ ] `/l/:slug` web pages + AR/CKB/EN assets  
- [ ] API delivery + phone capture  
- [ ] IG/Telegram keyword bots  
- [ ] 3-message nurture templates  

### Epic C — Checkout & payments
- [ ] Multi-supplier pre-pay summary UI  
- [ ] Wallet sheet error telemetry (`data-checkout-error`)  
- [ ] Idempotent webhook handlers + reconcile screen  
- [ ] COD fraud limits + clawback jobs  

### Epic D — Trust & catalog
- [ ] Publish checklist enforcement  
- [ ] Admin “trust debt” queue (mismatch / watermark)  
- [ ] Verified Seller badge rules  
- [ ] Dynamic OG renderer  

### Epic E — Creator & seller growth
- [ ] Promo codes + dashboard  
- [ ] Payout ledger + monthly export  
- [ ] Seller invite credits  
- [ ] Printable QR cards  

### Epic F — Wholesale ladder
- [ ] Dual price surfaces on PDP  
- [ ] MOQ stepper  
- [ ] Bundle / starter kit SKU type  
- [ ] Buyer tier engine  

---

## 12. Content & campaign calendar (first 30 days)

| Day | Asset | Channel | CTA |
|-----|-------|---------|-----|
| 1–3 | “3 mistakes buying bulk on IG” | IG/TikTok/Telegram | `جملة` |
| 4–6 | FIB vs COD explainer (on-site QR demo) | IG Reels | Open app / web |
| 7–9 | Seller list-in-24h | IG + Telegram | `تاجر` |
| 10–12 | Multi-supplier cart demo | IG | Deep link cart |
| 13–15 | Fake wholesale red flags | IG | Verified badge |
| 16–20 | Pilot creator briefing + codes | Private | First orders |
| 21–25 | Governorate/category SEO pages go live | Web | Organic |
| 26–30 | Closed-test push + review asks | Push/WA | Play / reorder |

---

## 13. Decision log (defaults unless overridden)

1. **Approach A checkout stays** (on-site pending sheet; no top-level wallet redirect).  
2. **CPA > CPM** for creators.  
3. **Phone OTP is identity** for capture and COD.  
4. **Wholesale prices shown locked** with unlock criteria (not “DM for price”).  
5. **Ocean blue `#2563EB`** on all share/OG surfaces.  
6. **Open Play by Day 90** unless a hard compliance blocker remains.  

---

## 14. Definition of done (Master Plan v1 execution)

The Master Plan is “in motion” when all are true:

1. Funnel dashboard shows the 8 steps for web + app  
2. Three lead magnets live in AR (CKB/EN if ready) with OTP capture  
3. At least 10 creators have codes and can see attributed **orders**  
4. Multi-supplier cart shows split deliveries before pay  
5. Catalog trust queue exists and is worked weekly  
6. Weekly growth + eng review uses the KPI scoreboard above  

---

## 15. Appendix — Source map

| Master Plan section | Primary sources |
|---------------------|-----------------|
| Creator physics / hooks | 50-reel ALLCAPTIONS report + `strategy_*.json` |
| Supplier economics / tiers | FALLBACK report §2 |
| 30/60/90 engineering table | ALLCAPTIONS roadmap |
| Risks | ALLCAPTIONS + FALLBACK anti-patterns |
| Stack constraints | Lani production notes (Flutter/Node, wallets, Play, web Approach A) |

---

**Bottom line:** Steal the **funnel physics** from creator education (anxiety → numbered promise → gate → proof → pay-for-outcome → compound), not the niche. Lani wins by making **multi-supplier checkout, local wallets, and trust** the demo — then instrumenting every leak and paying partners only when IQD clears the register.
