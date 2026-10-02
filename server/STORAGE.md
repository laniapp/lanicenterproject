# Official Linux layout (app + data)

## Paths

| What | Path | Mode |
|------|------|------|
| **App (API code)** | `/opt/lanicenter/server` | `750` |
| **Data (uploads + APKs)** | `/var/lib/lanicenter` | `750` |
| **Secrets** | `/opt/lanicenter/server/.env` | `600` |
| **Stable pointer** | `~/.local/share/lanicenter/current-server` → `/opt/lanicenter/server` | symlink |

```
/opt/lanicenter/server/          # git-deployed API (WorkingDirectory)
/var/lib/lanicenter/
├── uploads/                     # product images, avatars, brand, org videos
│   └── organizations/{sellerId}/…
└── releases/
    ├── site/                    # buyer .apk .exe .deb + version JSON
    ├── seller/                  # supplier builds
    └── staff/                   # admin builds
```

Repo paths are **symlinks** into the data root:

```
server/public/uploads         → /var/lib/lanicenter/uploads
server/public/site/releases   → /var/lib/lanicenter/releases/site
server/public/seller/releases → /var/lib/lanicenter/releases/seller
server/public/staff/releases  → /var/lib/lanicenter/releases/staff
```

Env: `LANI_DATA_ROOT=/var/lib/lanicenter`, `LANICENTER_SERVER_ROOT=/opt/lanicenter/server`.

Uploads are **not** world-readable; the API serves them via signed URLs (`MEDIA_SIGNING_SECRET`).

## One-time migration (Documents → official)

From Linux (needs sudo once):

```bash
sudo bash /opt/lanicenter/server/deploy/scripts/migrate-official-layout.sh
# or, before the first move:
# scp … migrate-official-layout.sh then:
sudo bash /tmp/migrate-official-layout.sh
```

This moves the tree out of `~/Documents/…`, hardens permissions, installs `lanicenter-api.service` with sandbox flags (`ProtectHome`, `PrivateTmp`, `ProtectSystem=strict`, …).

Storage-only refresh (already on `/opt`):

```bash
sudo bash /opt/lanicenter/server/deploy/scripts/setup-linux-storage.sh
sudo systemctl restart lanicenter-api
```

## After every PC server change

From Windows (`D:\lanicenterproject`):

```powershell
powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1
```

With release binaries built on PC:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/deploy-server-to-linux.ps1 -WithReleases
```

Deploy extracts into `/opt/lanicenter/server` (never under Documents).

Release-only SCP target: `/var/lib/lanicenter/releases/{site,seller,staff}/`.

## Host split

| Machine | Role |
|---------|------|
| **Windows PC** | Edit apps + server, Flutter/desktop builds |
| **Linux** | API, Postgres, tunnel, `/opt/lanicenter` + `/var/lib/lanicenter` |

Do **not** keep Flutter `build/` trees on Linux. See `docs/PC_MIGRATION.md`.
