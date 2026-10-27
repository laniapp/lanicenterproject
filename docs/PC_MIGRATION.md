# Lani Center — PC migration + chat handoff (2026-09-01)

> **ARCHIVE — Windows PC / Raman retired.** Active hosts: **randa-mac** (main developer laptop) + **Linux** (server). Follow [`DEV_HOSTS_WORKFLOW.md`](DEV_HOSTS_WORKFLOW.md) and [`RAND_AGENT_PLAYBOOK.md`](RAND_AGENT_PLAYBOOK.md).

This file captures historical Windows PC handoff notes. Do not treat Raman / `D:\lanicenterproject` as required for normal work.

---

## Host split (locked)

| Role | Machine | Does |
|------|---------|------|
| **Dev + Flutter builds** | Windows PC (`D:\lanicenterproject`, host `raman@100.88.218.37`) | Edit apps, `flutter build apk/windows`, Inno Setup, optional Authenticode |
| **Server + storage only** | Linux | Node/Prisma API under `/opt/lanicenter/server`, Cloudflare tunnel, data under `/var/lib/lanicenter` |
| **Do not** | Linux | Day-to-day Flutter `build/`, Windows `.exe` compilation, keeping `desktop-out/` as a second copy |

### Canonical paths (Linux)

```
/opt/lanicenter/server          # API (official)
/var/lib/lanicenter/            # uploads + releases (mode 750)
  uploads/
  releases/{site,seller,staff}/

server/public/uploads           → symlink into data root
server/public/*/releases        → symlink into data root
```

**After every PC server change:**

```powershell
powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1
# + -WithReleases when APK/exe/deb were built on PC
```

One-time official layout: `sudo bash server/deploy/scripts/migrate-official-layout.sh`  
Storage-only: `sudo bash server/deploy/scripts/setup-linux-storage.sh`  
Clean Linux junk: `bash server/deploy/scripts/linux-clean.sh`

Release SCP target:

```powershell
scp server/public/site/releases/lanicenter.apk adminuser@<linux>:/var/lib/lanicenter/releases/site/
```

### Catalog ship gate (2026-09-01)

Buyer app is QA-green; **catalog ASIN diversity** needs Linux reseed (titles already aligned).

- **Stage pack:** `powershell -ExecutionPolicy Bypass -File server/scripts/stage-catalog-pack-for-rdp.ps1` → Desktop `lani-catalog-reseed-pack.tgz`
- **Linux RDP:** `bash RUN-RESEED-DIVERSE-CATALOG.sh` (50-ASIN pool, ~5000 products)
- **Guide:** `docs/LINUX-CATALOG-RESEED.md` · `server/docs/catalog-ship-gate.md`
- **Do not** hammer prod API while 429; do not re-run per-product title PUT scripts

---

## This chat — what was decided / shipped

### Answers you locked
1. **LLM:** keep local Gemini/g4f proxy (`GEMINI_*`, `:1337`) — not “cloud listen” as the primary AI surface.
2. **Windows PFX:** no cert yet → document only; SmartScreen “Unknown publisher” remains until OV/EV `.pfx` on Windows PowerShell.
3. **Writes:** best-effort; confirm-before-write.

### Pivot: Android AppFunctions (not Admin chat + MCP)
On-device AI (Gemini / system agents) on the **buyer** app via Jetpack AppFunctions:

- Deps: `androidx.appfunctions:1.0.0-alpha10` + KSP; AGP **9.3.2**, Gradle **9.5**, compileSdk **37**
- Service: `BaseLaniBuyerAppFunctionService` → KSP `LaniBuyerAppFunctionService`
- Functions: `searchProducts`, `getProduct`, `getCart`, `addToCart`, `placeOrder`, `listOrders`
- Mutating actions require `confirm=false` (preview) then `confirm=true`
- Flutter mirrors session via MethodChannel `lanicenter/app_functions_session`
- Published buyer APK: **1.0.63+69** → `server/public/site/releases/lanicenter.apk`

Needs Android **API 36+** and a signed-in buyer for cart/orders.

Verify:

```bash
adb shell cmd app_function list-app-functions --package com.lanicenter.app
```

MCP / Admin OWNER AI chat from the older plan were **cancelled** in favor of AppFunctions.

### Windows signing (docs only)
See `packaging/README.md`. Sign only in **PowerShell on Windows** with `LANI_WIN_PFX_*`. Never bash `$env:`.

### POS API (supplier embedded POS)

- Code: `server/pos-api/` · unit: `lanicenter-pos-api.service` → `:3000` (localhost only)
- **Public URL (only):** `https://api.lanicenter.com/api/pos`
- **Retired:** `pos-api.lanicenter.com` — delete in Cloudflare Zero Trust → Tunnel → Public Hostname

### Earlier ops (still true)

- Installer / SSO downloads: `download.lanicenter.com` (opaque `/go` + `/dl` invites; no public listing of ops binaries). Legacy `supplier.` / `admin.` / `staff.` / `sellers.` hosts are retired for downloads.
- Buyer downloads stay public on `lanicenter.com`
- Admin/supplier desktop updater + F11 fullscreen parity
- Buyer marketplace web under `server/public/site/`

---

## Versions at handoff (approx)

| App | Version |
|-----|---------|
| Buyer APK | 1.0.63+69 |
| Admin | 1.0.23+24 (last known before this handoff) |
| Supplier | 1.0.20+21 (last known) |

Confirm with `*/releases/*-version.json` on Linux storage.

---

## Cleaned / expected on Linux after migration

Safe to delete on Linux (rebuild on PC anytime):

- `lanicenter/build/`, `lanicenter_admin/build/`, `lanicenter_supplier/build/`
- `desktop-out/` (local Setup copies; canonical copies live under `server/public/.../releases/`)

Keep on Linux:

- `server/` (code + `node_modules` if you run API here)
- `server/public/**` (release storage)
- Repo source (sync with PC via git)

---

## PC checklist (first day)

1. Sync repo to `D:\lanicenterproject` (git pull / copy).
2. Flutter SDK: `C:\src\flutter\bin` (or your path); Android SDK with **API 36–37**.
3. Buyer AppFunctions: open `lanicenter/android` — already wired; rebuild APK on PC after further edits.
4. Inno Setup 6 for Windows installers; optional PFX when purchased.
5. Point publish scripts at the same `server/public/...` trees (local clone that deploys to Linux, or scp after publish).
6. Do **not** expect Linux Cursor sessions to run `flutter build apk` for routine work anymore.

---

## Related docs

- `packaging/README.md` — desktop installers + Authenticode
- `server/docs/db.md` — DB conventions
- `packages/lani_design/DESIGN_PACK.md` — Ocean UI
- Buyer AppFunctions sources: `lanicenter/android/app/src/main/kotlin/com/lanicenter/app/appfunctions/`
