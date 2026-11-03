# Model routing

Use a fast model for about 80% of daily work. Save a reasoning model for money, schema, and tenant bugs.

## Fast / economy

Default for UI layout, style tweaks, a single method, a unit test, docs, and git chores.

Rule: stay on a fast model so the monthly fast-request pool is not spent on small edits. Read the symbol you will change. Do not paste the whole app into context.

## Frontier reasoning

Reserve a thinking model for:

- Prisma schema migrations
- Payment webhooks, including `packages/lani_qi_payment`
- Multi-vendor stock and wallet transactions in `server/`
- POS sync in `server/pos-api/`
- Auth and tenant-isolation bugs

Rule: write the short plan before the edit. That keeps the context to the files that will change.

Composer is fine beside a fast edit. It is not a substitute for the reasoning model on a payment or migration.
