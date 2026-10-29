# Session brief (rolling)

- **STOP other Cursor:** run `./scripts/sync-both.sh` before any edit. Both folders must match.
- Mac: `/Users/rand/Projects/lanicenterproject` (this chat on `area/buyer` + server). Linux API: `100.109.172.92` `/opt/lanicenter/server`.
- Primary git: Forgejo `origin`, then `github-backup`.
- **Branch tip:** `area/buyer` @ `b396e53` — IQ phone `770 123 4567` (no leading 0, phone keypad); OTP = Telegram→WhatsApp (no SMS for buyer); checkout lock + Google PFP.
- **Linux follow-up:** pull `area/buyer` (or merge to server), run Prisma migrate `20261030020000_buyer_phone_verified`, restart API so `requireBuyerPhoneVerified` + Google avatar persist are live.
- **AI cheap path:** MWAPI 2-tier; compact Kurdish prompts; skip chat dialect AI round-trip (`AI_CHAT_DIALECT_NORMALIZE=0`); ephemeral prompt cache + 30d SHA-256 response cache; singleton OpenAI client; lower default max_tokens.
- **Google Sign-In:** API OK with Flutter headers. Debug SHA-1 `12:EA:56:0B:E9:F4:27:4F:E4:F1:27:D2:82:E8:81:CC:E6:A8:23:A6` must be added in Firebase for debug installs. Upload/Play SHAs already registered — use release-signed APK for phone Google login. Re-sign-in with Google once to pull PFP after deploy.
- `/api/health` now public on `api.lanicenter.com` (no JSON header required). Storefront still needs Accept/X-Client.
- Never commit `secrets/` or `key.properties` or `MWAPI_API_KEY`.
- Roster: server+buyer claimed by Shankar (this chat); design randa-mac; supplier Shankar; support rand.bahadinpsn.
- Never force-push `main`.
