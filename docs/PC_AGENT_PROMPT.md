# ARCHIVE — Windows PC / Raman agent prompt (retired)

> **Do not use for new chats.** Active SoT: [`RAND_AGENT_PLAYBOOK.md`](RAND_AGENT_PLAYBOOK.md), [`DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md), [`agent/SESSION_BRIEF.md`](agent/SESSION_BRIEF.md). Hosts: **randa-mac** (main laptop) + **Linux** (server).

Historical prompt below (Windows PC build machine):

You are continuing Lani Center on the **Windows PC** build/dev machine. Read these first if present:
- `docs/PC_MIGRATION.md`
- `server/STORAGE.md`
- `packaging/README.md`
- `server/docs/db.md`
- `packages/lani_design/DESIGN_PACK.md`
- `.cursor/skills/lani-design-pack/SKILL.md`
- `.cursor/rules/` (especially `dev-hosts-mac-linux.mdc`, `forui-ocean-design.mdc`, `db-conventions.mdc`, publish APK rules)

## Repo / hosts

- Monorepo root on PC: `D:\lanicenterproject` (Tailscale/host often `raman@100.88.218.37`).
- Flutter on PC: typically `C:\src\flutter\bin`.
- **Linux** is **API + release storage only** — do not treat Linux as the Flutter build machine.
- Canonical release storage (served from Linux):
  - Buyer: `server/public/site/releases/`
  - Supplier: `server/public/seller/releases/`
  - Admin: `server/public/staff/releases/`
- After building on PC, publish into those paths (local clone that deploys to Linux, or rsync/scp to Linux). See `server/STORAGE.md`.
- Linux was cleaned of `*/build/` and `desktop-out/`; do not recreate large build trees on Linux for routine work.

## Apps

| App | Path | Package / notes |
|-----|------|-----------------|
| Buyer | `lanicenter/` | `com.lanicenter.app` — marketplace |
| Supplier | `lanicenter_supplier/` | seller ops |
| Admin | `lanicenter_admin/` | staff ops |
| Shared UI | `packages/lani_design/` | Ocean `#2563EB`; Forui via Lani kit only |
| API | `server/` | Node/Prisma; local often `:3010`; public via Cloudflare |

Design: Ocean primary only. Use `LaniPrimaryButton`, `LaniTextField`, `LaniPanel`, etc. — no app-local chrome kits; no Forest/gold/teal as brand primary.

DB: tenant root = `Seller.id`. Settings `seller:{sellerId}:{shortKey}`. Money via `WalletLedgerEntry` / `OrderSettlement`. No `deletedAt`. See `server/docs/db.md`.

## Locked product decisions (do not reverse unless user says)

1. LLM for server-side helpers: keep **local Gemini/g4f proxy** (`GEMINI_*`, port `:1337`) — not “cloud ChatGPT listen” as the main AI product surface.
2. **No Windows Authenticode PFX yet** — document/sign only when cert exists; SmartScreen “Unknown publisher” is expected. Sign only in **PowerShell** with `LANI_WIN_PFX_PATH` / `LANI_WIN_PFX_PASSWORD` (never bash `$env:`).
3. Destructive AI actions: **confirm-before-write**.

## AI integration (shipped direction)

**Primary:** Android **Jetpack AppFunctions** on the **buyer** app so on-device assistants (Gemini / system agents) can discover and call app capabilities — **not** Admin chat UI + MCP for ChatGPT (that plan was cancelled).

Buyer AppFunctions (already in tree):
- Location: `lanicenter/android/app/src/main/kotlin/com/lanicenter/app/appfunctions/`
- `BaseLaniBuyerAppFunctionService` → KSP generates `LaniBuyerAppFunctionService`
- Deps: `androidx.appfunctions:1.0.0-alpha10` + KSP; buyer Android uses AGP **9.3.2**, Gradle **9.5**, compileSdk **37**
- Functions: `searchProducts`, `getProduct`, `getCart`, `addToCart`, `placeOrder`, `listOrders`
- Writes: call with `confirm=false` for preview, then `confirm=true` after user OK
- Session: Flutter MethodChannel `lanicenter/app_functions_session` mirrors access token + API base for native HTTP
- Needs Android **API 36+** runtime; cart/orders need signed-in buyer
- Last published buyer APK from Linux session: **1.0.63+69** → `server/public/site/releases/lanicenter.apk`

Verify on device:
```text
adb shell cmd app_function list-app-functions --package com.lanicenter.app
```

Admin/supplier AppFunctions were **not** added yet.

## Other recent truths still in force

- Ops hosts: `staff.lanicenter.com`, `sellers.lanicenter.com` — opaque install invites `/go/:token` → `/dl/...`; no public listing of ops release binaries. Buyer downloads stay public on `lanicenter.com`.
- Admin/supplier desktop: window_manager, F11 borderless fullscreen, updater parity with buyer; APK install wording only on Android.
- Buyer marketplace web: `server/public/site/` (`index.html`, `shop.html`, `product.html`, Ocean CSS).
- Do not run `flutter build apk|…` or publish scripts unless user asks **or** you are on PC and the publish rules apply for apps you edited this session. On Linux agents: never auto-publish APKs.

## Versions to confirm from JSON on disk

- Buyer ~ `1.0.63+69`
- Admin ~ `1.0.23+24`
- Supplier ~ `1.0.20+21`  
(Re-read `*-version.json` / `app-version.json` under each `releases/` folder.)

## How you should work on this PC

1. Sync/pull latest repo to `D:\lanicenterproject` (include Linux handoff commits if any).
2. Build Flutter/desktop **here**; push artifacts to Linux `server/public/.../releases/`.
3. Prefer editing code + shipping from PC; leave Linux for running `server/` and holding storage.
4. Follow Ocean design pack for any UI.
5. Do not invent MCP/Admin AI chat unless the user explicitly asks again.
6. When unsure, read `docs/PC_MIGRATION.md` and ask before destructive cleans or force-pushes.

Acknowledge you understand the host split, AppFunctions direction, storage paths, and locked decisions — then wait for my next task (or propose the first PC checklist step if I ask you to continue).
