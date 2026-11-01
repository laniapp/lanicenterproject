# Session brief (rolling)

- **Full match tip:** `2b8bc94` on `main` + all `area/*` (Forgejo `origin` + `github-backup`).
- **Landed:** storefront text search (LC-SKU / Zamzam fuzzy) + buyer AI Latin brand search (`liteSearchAi` / `productI18n`).
- **Live API:** `/opt/lanicenter/server` redeployed from `area/server@2b8bc94`; health 200.
- **KYC:** in-app Bearer media only; `api.*` browser tabs 404.
- **STOP other Cursor:** `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. SSH: `ssh lanicenter`.
- Never commit secrets. Never force-push `main`.
