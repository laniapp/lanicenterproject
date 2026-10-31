# Session brief (rolling)

- **Branch tip everywhere:** `0d7c54d` on `main` + all `area/*` (Forgejo `origin` + `github-backup`).
- **KYC:** Admin loads docs in-app via Bearer `GET /api/platform/kyc/sellers/:id/documents/:docId/file`. Browser tabs on `api.*` for KYC → 404. No `signedUrl` in API JSON.
- **Security:** HSTS + COOP + CORP on responses. ZAP baseline: `server/deploy/scripts/zap-baseline.sh` (running on homeserver → `/opt/lanicenter/security/zap/`).
- **Live API:** redeployed `/opt/lanicenter/server` from `0d7c54d`.
- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit.
- Mac: `/Users/rand/Projects/lanicenterproject`. Linux API: `100.109.172.92` `/opt/lanicenter/server`. SSH: `ssh lanicenter`.
- **Storefront search fix:** UUID≠LC-id rank drop + Zamzam≠bathroom fuzzy — `area/server` `9d12904`.
- Never commit secrets. Never force-push `main`.
