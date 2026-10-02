# Free dropship / sourcing policy (Lani)

**Truth:** Amazon Seller, eBay Export, Alibaba seller memberships, SP-API, and “auto-buy” marketplaces are **not free**. Stop paying for those if the goal is a **fully free system**.

The **product itself** (and shipping to the customer) always costs money when you fulfill a real order. “Free system” here means **$0 software / $0 SaaS / $0 marketplace seller fees**.

## Keep (already free on your PC)

| Piece | Cost |
|--------|------|
| Lani API + Postgres on your machine | Electricity only |
| Cloudflare Free + Tunnel | $0 |
| ntfy push | $0 |
| Local Gemini (g4f :1337) | $0 (flaky free backends) |
| Homeserver SMTP (lani-mail) | $0 |
| Buyer / supplier / admin apps you host | $0 |
| COD | No gateway fee |
| Bazaar FX rate (`BAZAAR_USD_IQD_RATE`) | $0 |

## Stop / do not require for “free dropship”

| Piece | Why |
|--------|------|
| Brevo / Resend / SendPulse free tiers | Trial quotas — use homeserver SMTP |
| Pollinations / NRX Vercel FX | Replaced by g4f + bazaar rate |
| Amazon Seller Central + SP-API | Fees, deposits, not free |
| eBay Export seller account | Not free long-term |
| Alibaba paid seller / Gold Supplier | Not free |
| Paid dropship SaaS (DSers, Spocket, CJ paid tiers, etc.) | Monthly bills |

Leave adapters as stubs or disabled:

```bash
AMAZON_DROPSHIP_ENABLED=0
EBAY_DROPSHIP_ENABLED=0
```

## Free fulfillment models that fit Lani

1. **Local / wholesaler suppliers (already in product)**  
   Sellers list stock; you or divider/wholesaler ship. No Amazon account. **$0 platform fee.**

2. **Manual dropship (admin)**  
   Buyer pays on Lani (COD or free-tier wallets). Admin buys the item as a normal shopper (Amazon/eBay/AliExpress **buyer** cart — no seller account) and ships to the customer. Software stays free; you only pay for the product when an order exists.

3. **Public URL → AI import (no paid API)**  
   Admin pastes a product link → scrape + local Gemini → create DROPSHIP catalog row. Fulfillment stays **manual** until you choose to pay for automation.

4. **Supplier-owned catalog only**  
   No platform Amazon buy at all. Pure marketplace. Fully free ops stack.

## What can never be $0

- The physical product + shipping for each sold order  
- SMS OTP (OTPIQ) if you keep SMS  
- Payment wallet merchant fees when online pay is used  
- Electricity / ISP  

## Seed fee-only catalog (no monthly)

**Do not use the bulk seed for a live shop.** The generative seed
(`scripts/seed-fee-only-catalog.ts`) creates placeholder images and nonsense
variant titles — it was removed from the live catalog.

Real AliExpress/DHgate/etc. items need either:
- Admin paste of a **real product URL** (`/api/platform/dropship/add-from-url`), or
- A free pay-per-use product API key (see links in chat history).

Fee-only sources (no Temu): AliExpress, DHgate, Alibaba, Printful, CJ.
