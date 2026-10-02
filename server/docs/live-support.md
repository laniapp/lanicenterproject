# Live support — Lani Center (Chatwoot CE)

White-labeled Chatwoot CE + Lani bridge. **Staff desk is not advertised on the public site.**

## Surfaces

| URL | Who | Notes |
|-----|-----|--------|
| `https://support.lanicenter.com/` | Public | Help portal only (no staff links) |
| `https://support.lanicenter.com/help` | Public | Help articles (served by API static files) |
| Generated `/go/<token>` | Staff | Expiring invite from Admin app → cookie → `/app` login |
| Env break-glass (`SUPPORT_DESK_ENTRY_PATH`) | Ops emergency | Forever path; prefer invites |
| Buyer app → Live support | Shoppers | Native Flutter chat |

`lanicenter.com/app` and public “Staff desk” links are removed. Never share `/app/login` — without the gate cookie it returns **404**.

## How to use (staff phone)

1. In **Lani Center Staff** (admin app) open **Desk links** → Generate (default 24h, 5 opens; or 1h / 7d / one-time).
2. Copy the HTTPS URL and send privately (WhatsApp/Signal) to the agent.
3. Agent opens the link on their **phone browser** once → cookie is set → redirect to `/app` → log in with desk credentials.
4. After expiry, revoke, or max opens, the link returns **404**; mint a new one.
5. Optional: set `SUPPORT_DESK_CIDRS` to your **own VPN** egress IPs so the desk works only from VPN without relying on the cookie.

Cookie TTL matches the invite’s remaining life (capped at 7 days). We are **not** using Cloudflare Access or Tencent IOA for this. When you ship a Lani VPN app, point staff through it and lock `SUPPORT_DESK_CIDRS`.

### Platform API (admin JWT)

| Method | Path |
|--------|------|
| POST | `/api/platform/support-desk/invites` `{ expiresInHours, maxUses, oneTime?, label? }` |
| GET | `/api/platform/support-desk/invites` |
| POST | `/api/platform/support-desk/invites/:id/revoke` |

## Live draft

Buyer app posts composer text to `POST /api/support/live-draft` (api host). Agents on `support.*` see a **Typing now** strip (injected into `/app`) and the Live draft Dashboard App. Desk UI hides Campaigns / Reports / Help Center / Mentions / etc.

## Env

```bash
SUPPORT_DESK_ENTRY_PATH=/go/<random>
SUPPORT_DESK_COOKIE_SECRET=<random>
SUPPORT_DESK_CIDRS=   # optional VPN egress, e.g. 203.0.113.0/24
SUPPORT_GATEWAY_SECRET=<worker secret>
```

## Chatwoot

```bash
cd lanicenter_support
# FRONTEND_URL=https://support.lanicenter.com
./scripts/start.sh
LANI_APP_HOST=https://support.lanicenter.com ./scripts/phase2-desk-pack.sh
```

Dashboard Apps (after secret entry cookie):

- Live draft → `https://support.lanicenter.com/support-agent/live-draft.html`
- Visitor context → `https://support.lanicenter.com/support-agent/visitor-context.html`

## Native buyer chat BFF

| Method | Path |
|--------|------|
| POST | `/api/support/chat/session` |
| GET/POST | `/api/support/chat/messages` (multipart `file` for attachments) |
| PATCH | `/api/support/chat/messages/:id/csat` |
| POST | `/api/support/chat/typing` |
| PATCH | `/api/support/chat/identify` |

Buyer Flutter also opens ActionCable at `wss://support.lanicenter.com/cable` with the contact `pubsubToken` (RoomChannel) for live messages + agent typing. HTTP poll is fallback when the cable is down.

Open chat with context: `/support/chat?orderId=…&source=order_detail` (or `source=ai_assistant`). Session identify stores `order_id` / `buyer_id` custom attributes for the Visitor context Dashboard App.

## Staff phone (PWA tip)

After opening an invite `/go/…` once, use the browser **Add to Home Screen** so the desk opens like an app. Allow notifications when prompted so new buyer messages are harder to miss.

## Do not confuse with

- Seller order chat (`err_chat_disabled`)
- Inquiry / RFQ
