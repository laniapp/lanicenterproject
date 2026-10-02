# Lani Center live support (self-hosted Chatwoot CE, white-labeled)

This folder runs **[Chatwoot](https://github.com/chatwoot/chatwoot)** Community Edition under Docker, but every **user-facing** name, logo, and “powered by” string is **Lani Center** — not Chatwoot.

| Role | URL |
|------|-----|
| Agent dashboard | `https://support.lanicenter.com/app` (Cloudflare Access / IOA VPN only) |
| Public help | `https://support.lanicenter.com/` (Epic-style portal) |
| Buyer chat | Native Flutter in the app (not a website WebView) |

## Quick start

```bash
cd lanicenter_support
chmod +x scripts/*.sh
./scripts/start.sh
```

1. Open the dashboard → create **first agent** (signup is disabled after; use `ENABLE_ACCOUNT_SIGNUP=true` once if needed).
2. **Settings → Inboxes → Add inbox → Website**.
3. Copy the **website token**.
4. Put it in buyer `.env`:

```bash
SUPPORT_CHAT_BASE=https://support.lanicenter.com
SUPPORT_CHAT_WEBSITE_TOKEN=your_website_token
```

5. Re-apply branding anytime:

```bash
./scripts/apply-branding.sh
```

6. Enable desk upgrades (CSAT, macros, hours, Dashboard Apps):

```bash
./scripts/phase2-desk-pack.sh
```

Dashboard Apps (after pack):

- Live draft → `https://lanicenter.com/support-agent/live-draft.html`
- Visitor context → `https://lanicenter.com/support-agent/visitor-context.html`

See [`server/docs/live-support.md`](../server/docs/live-support.md) for the live-draft API.

## Branding (env)

Set in `.env` (already filled for Lani):

- `INSTALLATION_NAME=Lani Center`
- `BRAND_NAME=Lani Center`
- `BRAND_URL` / `WIDGET_BRAND_URL=https://lanicenter.com`
- `LOGO` / `LOGO_DARK` / `LOGO_THUMBNAIL` → served from API ` /site/brand/… `

After changing logo URLs (production HTTPS), update `.env` and run `apply-branding.sh`.

## Production

- Point Cloudflare Tunnel / Nginx to host port **3020**.
- Set `FRONTEND_URL=https://support.lanicenter.com` and `FORCE_SSL=true`.
- Use public HTTPS logo URLs (same host or `https://api.lanicenter.com/site/brand/…`).
- SMTP optional (agent invites / email channel).

## License note

We use the **`latest-ce`** image (Community / MIT). Do not redistribute a rebranded SaaS clone of Chatwoot Cloud; this is an internal Lani Center support desk.
