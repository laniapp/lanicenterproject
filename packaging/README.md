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
