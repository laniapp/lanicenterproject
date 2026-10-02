# Amazon Seller setup (for Lani dropship)

Resume notes from 2026-08-22. Goal: get Seller Central + SP-API credentials so Lani can **buy** Amazon items for dropship orders. Account type: **Individual** (no registered company).

## Questionnaire answers already chosen

| Step | Choice |
|------|--------|
| Business type | **Individual (I don't have a registered business)** |
| Product types | **I don't have any products to sell yet** |
| Primary category | **Skip for now** |
| Selling experience | **I haven't started selling products yet** |
| Sell to gov / schools / B2B | **No, and I don't plan to** |

Finish remaining Seller Central steps (identity, bank, tax, phone) honestly as yourself.

## After account is live

1. In Seller Central / Developer Central, create an SP-API app and get:
   - Client ID
   - Client Secret
   - Refresh Token
2. Put on server (local `.env` + Render):

```bash
AMAZON_DROPSHIP_ENABLED=1
AMAZON_SP_CLIENT_ID=...
AMAZON_SP_CLIENT_SECRET=...
AMAZON_SP_REFRESH_TOKEN=...
```

3. Ensure local Gemini proxy is running (`http://localhost:1337/v1`, model `gemini-pro`, key `g4f`) for Admin Explore / AI add + supplier translate.
4. Tell the agent: wire real purchase in `server/src/services/dropship/amazonAdapter.ts` (still a stub: `AMZ-STUB-…`).

## Also useful (buying)

Seller Central is for **selling on Amazon**. For placing buy orders as a customer, also create **Amazon Business** with the same person/account when possible.

## Do not confuse

- Lani **admins** manage dropship catalog (Admin app → Dropshipping).
- Suppliers do **not** manage Amazon dropship.
- Until the stub is replaced + creds set, paid Lani dropship orders do **not** place real Amazon purchases.
