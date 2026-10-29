# Session brief (rolling)

## Seller KYC perfection (2026-10-29)

- Server `area/server` **f217970** — Express 4 private media fix, catalog archive/KYC filters, forensic + idCard migrate, `pendingKyc`
- Supplier `area/supplier` **a51482e** — fail-closed gate, device meta, KYC ID uploads
- Admin `area/admin` **4e8a146** — faultyKinds, legal/forensic, pending count
- GitHub PRs: [#10](https://github.com/lanicenter/lanicenterproject/pull/10) server, [#11](https://github.com/lanicenter/lanicenterproject/pull/11) supplier, [#12](https://github.com/lanicenter/lanicenterproject/pull/12) admin (merge server first)
- Forgejo: `main...area/{server,supplier,admin}` on :3040 — open MRs there for primary merge
- Linux API smoke: health 200; nested kyc-private → 410; auth gates 401
- Mac device e2e after merge: draft → submit → approve/reject/suspend

- Host: randa-mac (main developer laptop)
- **Primary git:** private Forgejo on Linux Tailscale — `origin` → `git@lanicenter-git:lani/lanicenterproject.git` ([`docs/FORGEJO.md`](../FORGEJO.md))
- **GitHub:** `github-backup` only (PRIVATE cold freeze) — never public
- UI: `http://100.109.172.92:3040/` · SSH port `3042` · org `lani` · admin `lanicenter`
- `main` protected on Forgejo (no direct / force push); local pre-push guard still installed
- Device run: no Rawezh phone; profile = `lanicenter/scripts/run-profile.sh` (macOS); iOS Simulator = debug only
- Buyer bug pass: [`BUYER_BUG_PASS_2026-10-28.md`](BUYER_BUG_PASS_2026-10-28.md) (images 1–6 + N1–N3)
- Do not: Raman; auto APK; Associated Domains until paid Apple; workers writing `.cursor`; public git URLs
