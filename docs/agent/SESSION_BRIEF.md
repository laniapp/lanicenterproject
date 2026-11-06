# Session brief

**Host:** Linux homeserver — Shankar owner  
**KYC polish 2026-11-06:**
- area/supplier 05bfdddb
- area/server ac9c58d3 (live)
- area/admin 3d497b68

**Integration:** GitHub PR13 server MERGED, PR14 supplier MERGED; admin MR needed on Forgejo (main protected). Phone QA pending device/APK. No APK this turn.


## Prior
# Session brief

**Host:** Linux homeserver (lanicenter) — Shankar owner  
**KYC bank-lite (2026-11-06):**
- `area/supplier` `fc6870a3` — camera-only CamScanner harden + ML Kit OCR/face gate
- `area/server` `6954ba51` — camera enforce + KYC_DOC_UPLOAD forensics + captureAssist (live `/opt`)
- `area/admin` `77c0dcdd` — review assist + ID/selfie compare

**Mac:** `git fetch origin` then pull each area. APK rebuild only when asked.


## Prior
# Session brief (rolling)

- **“migrate”** = `prisma migrate deploy` on Linux live (`/opt/lanicenter/server`) + any Mac DB in use. No asking. See playbook §11.
- Support desk buyer-typing strip shows in open chats only (not login/inbox). V5 inject live. `area/server` @ `ef1df42`.

- Admin app matches the supplier shell (white rail, glass phone dock, light theme) and keeps the rose brand. Every active operator sees and can run every desk: hide products, send a WhatsApp code, edit operators, and open finance, security, and settings.
- Buyer 1.0.139 (1789711403) is on Play closed testing and sent for review. Live support retries the session before it shows the unavailable screen. Testers stay on 1.0.138 until Play publishes 1.0.139.
- Login codes stay on OTPIQ WhatsApp, then SMS.
- Forgejo work is on area/admin. Server operator access is in the same session on area/server.
