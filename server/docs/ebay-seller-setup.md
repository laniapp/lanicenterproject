# eBay Export (Iraq) seller signup — Lani dropship

Resume notes from 2026-08-23. Goal: eBay seller / Export account so Lani can **buy** (or list) eBay items for platform dropship. Prefer **Individual**, same as Amazon.

Form URL: `https://export.ebay.com/en/new/` (region IQ).

## Filled so far (Rand)

| Field | Value |
|--------|--------|
| Country/Region | Iraq |
| Phone | +964 771 109 5000 |
| Email | rand.bahadinpsn@gmail.com |
| Full name | Rand Bahadin |
| Business name | Lani Center |
| How do you plan to sell? | **As an Individual** ← select this |

## Recommended answers (rest of form)

| Field | Choose |
|--------|--------|
| Do you currently export/import? | **No** (or “Just starting” / equivalent if listed) |
| Choose the type of business | Skip / N/A if Individual hides it; if required pick closest to **Retail / General merchandise** |
| What do you mainly sell? | **General** / **Other** / broad category (not a niche you don’t stock) — or skip if optional |
| How many different products? | **1–10** or lowest bucket (platform-operated, small start) |
| Typical price range | Mid retail, e.g. **$10–$50** or average you actually sell |
| Do you currently sell online elsewhere? | **Yes** → your site / Lani Center app (if asked for URL: `https://lanicenter.com` or your live buyer host) |

## After submit

1. Finish email / phone verification eBay sends.
2. Complete identity / payout details when asked (bank for Iraq Export flow).
3. When OAuth / API access is available, put token in server env (`EBAY_OAUTH_TOKEN`, `EBAY_DROPSHIP_ENABLED=1`) — see `ebayAdapter.ts`.  
   **Today the adapter is still a stub** (`EBY-STUB-…`); real purchase is not live until that is wired.

## Notes

- “Business name: Lani Center” is fine on Individual; it is a trade name, not a claim you are a registered company.
- Prefer Individual over “As a Business” unless you have company papers ready.
- **Two people working together ≠ Business account.** Individual = legal account type (one person’s ID / no company registration). Business = registered company docs. Teammates can still work in the same store; they don’t force “As a Business.”
