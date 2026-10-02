# Retired — POS has no separate tunnel hostname

POS cloud sync uses the main Lani Center API only:

**`https://api.lanicenter.com/api/pos`**

- Nest service: `lanicenter-pos-api.service` on `http://127.0.0.1:3000`
- Reverse proxy: `api.lanicenter.com` → `:3010` → `/api/pos/*` → `:3000`

Remove `pos-api.lanicenter.com` from Cloudflare Zero Trust tunnel public hostnames and DNS if still present.

See `server/deploy/cloudflared/config.yml` for the reference ingress list (no pos-api).
