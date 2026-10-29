# Session brief (rolling)

## Seller KYC (2026-10-29, Linux / Shankar)

- Schema + APIs on **`area/server` @ `013eaf7`** — migration `20261029010000_seller_kyc_onboarding` applied; private `LANI_DATA_ROOT/kyc/`; product create/update gated on `APPROVED`.
- Supplier wizard on **`area/supplier` @ `05642dc`** — `/kyc` 4-step + dashboard/products gate.
- Admin review on **`area/admin` @ `fcb175e`** — nav **Seller KYC** `/kyc-review` (approve/reject/suspend + signed media).
- Mac: `git fetch origin` those three branches. Merge to `main` via MR when ready. Existing live sellers backfilled `APPROVED`.

- Host: randa-mac (main developer laptop)
- **Primary git:** private Forgejo on Linux Tailscale — `origin` → `git@lanicenter-git:lani/lanicenterproject.git` ([`docs/FORGEJO.md`](../FORGEJO.md))
- **GitHub:** `github-backup` only (PRIVATE cold freeze) — never public
- UI: `http://100.109.172.92:3040/` · SSH port `3042` · org `lani` · admin `lanicenter`
- `main` protected on Forgejo (no direct / force push); local pre-push guard still installed
- Device run: no Rawezh phone; profile = `lanicenter/scripts/run-profile.sh` (macOS); iOS Simulator = debug only
- Buyer bug pass: [`BUYER_BUG_PASS_2026-10-28.md`](BUYER_BUG_PASS_2026-10-28.md) (images 1–6 + N1–N3)
- Do not: Raman; auto APK; Associated Domains until paid Apple; workers writing `.cursor`; public git URLs
