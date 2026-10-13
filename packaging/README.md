# Desktop installers

## Where to build (host split)

| Work | Machine |
|------|---------|
| Flutter APK / Windows Setup / Inno | **Windows PC** (`D:\lanicenterproject`) |
| API process + **release storage** | **Linux** → `server/public/{site,seller,staff}/releases/` |

See `docs/PC_MIGRATION.md` and `server/STORAGE.md`. Do not keep day-to-day Flutter `build/` or `desktop-out/` on Linux.

## Choice (why)

| Platform | Ship | Why |
|----------|------|-----|
| **Windows** | **Setup `.exe` (Inno Setup)** | Wizard, Start Menu + desktop shortcuts, clean uninstall, silent `/VERYSILENT`. Prefer over raw zip. **MSI** only if you need Group Policy / enterprise SCCM later. |
| **Linux** | **`.deb` (amd64)** | Proper install under `/opt`, menu entry, `apt remove`. Prefer over a loose zip. **AppImage** is fine as a portable secondary; not a system installer. |

Do **not** ship unsigned MSI as the primary consumer path — SmartScreen + setup UX are worse without enterprise tooling. Keep zip artifacts as portable fallbacks.

## Build

```bash
# Linux .deb (this host) — uses release bundles or published zips
./packaging/linux/build-deb.sh all

# Windows Setup.exe (on Windows build host with Inno Setup 6)
powershell -File packaging/windows/build-installer.ps1 -App all
```

### CI (POS Windows)

GitHub Actions workflow [`.github/workflows/pos-windows.yml`](../.github/workflows/pos-windows.yml) (`workflow_dispatch` + path-filtered PRs) builds `lanicenter_pos` on `windows-latest`:

1. Flutter stable → `flutter build windows --release`
2. Always uploads artifact **`lanicenter-pos-windows-bundle`** (Release folder zip)
3. Runs `packaging/windows/build-installer.ps1 -App pos` when Inno Setup 6 can be installed (Chocolatey). On success, also uploads **`lanicenter-pos-windows-setup`** (`lanicenter-pos-windows.exe`)

Authenticode signing is **not** done in CI (no `LANI_WIN_PFX_*` secrets). If Inno fails on the runner, use the bundle zip on a packaging host and re-run `build-installer.ps1 -App pos`.

**Trigger / download:**

```bash
# Requires GitHub auth (repo Actions write). Origin CLI has no workflow_run command.
gh auth login   # or: export GH_TOKEN=<PAT with actions:write>
gh workflow run pos-windows.yml --ref <branch>
gh run watch    # then: gh run download <run-id>
```

Or UI: **Actions → POS Windows → Run workflow** → choose branch → download artifacts from the run page.

### CI (POS Android)

GitHub Actions workflow [`.github/workflows/pos-android.yml`](../.github/workflows/pos-android.yml) (`workflow_dispatch` + path-filtered PRs) builds `lanicenter_pos` on `ubuntu-latest`:

1. Flutter stable + Java 17 → `flutter build apk --debug`
2. Uploads artifact **`lanicenter-pos-android-debug`** (`app-debug.apk`)
3. **Release APK skipped** in CI (no `android/key.properties` / keystore secrets; gradle refuses debug-signed release)

```bash
gh workflow run pos-android.yml --ref <branch>
gh run watch
gh run download <run-id> -n lanicenter-pos-android-debug
```

Or UI: **Actions → POS Android → Run workflow** → download **`lanicenter-pos-android-debug`**.
## Windows SmartScreen / “Unknown publisher”

That warning means the Setup is **not Authenticode-signed**. Icons/logos do not clear it.
Signing is **deferred until a CA `.pfx` exists** on the Windows build host — do not expect Linux bash to sign `.exe` files.

1. Buy an **OV or EV code signing** certificate (DigiCert, Sectigo, SSL.com, or Azure Trusted Signing).
2. Export a `.pfx` with private key onto the Windows PC (e.g. `D:\certs\lanicenter-codesign.pfx`).
3. On the **Windows** build host, open **PowerShell** (not Git Bash / WSL). `$env:…` is PowerShell syntax and fails in bash:

```powershell
# From an elevated or normal PowerShell session on the Windows build PC:
$env:LANI_WIN_PFX_PATH = 'D:\certs\lanicenter-codesign.pfx'
$env:LANI_WIN_PFX_PASSWORD = '***'
Set-Location D:\lanicenterproject
powershell -File packaging/windows/build-installer.ps1 -App all
# or sign existing builds:
powershell -File packaging/windows/sign-installer.ps1 -Files @(
  'D:\lanicenterproject\server\public\seller\releases\lanicenter-supplier-windows.exe',
  'D:\lanicenterproject\server\public\staff\releases\lanicenter-admin-windows.exe',
  'D:\lanicenterproject\server\public\site\releases\lanicenter-windows.exe'
)
```

4. After signing, sync signed installers back to Linux `server/public/.../releases/` and refresh desktop manifests (`packaging/publish-desktop-manifest.sh`).

Self-signed certificates do **not** make Windows show the app as trusted.
Until a CA cert is installed, users click **More info → Run anyway**.

Publish destinations match existing release trees:

| App | Windows | Linux |
|-----|---------|-------|
| Buyer | `server/public/site/releases/lanicenter-windows.exe` | `…/lanicenter-linux.deb` |
| Supplier | `server/public/seller/releases/lanicenter-supplier-windows.exe` | `…/lanicenter-supplier-linux.deb` |
| Admin | `server/public/staff/releases/lanicenter-admin-windows.exe` | `…/lanicenter-admin-linux.deb` |
| POS | `server/public/pos/releases/lanicenter-pos-windows.exe` | `…/lanicenter-pos-linux.deb` |

Phone ↔ Windows POS feature contract: `docs/POS_PHONE_PC_PARITY.md`.
