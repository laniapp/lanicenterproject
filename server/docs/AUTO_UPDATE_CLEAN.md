# Server auto-update + clean

Keeps the Linux host (`lanicenter`) on the latest GitHub code and removes build junk / caches.

## One-time setup (on the server)

```bash
cd /home/adminuser/Documents/flutterprojects/lanicenterproject

# 1) Point git at GitHub (if needed)
git remote add origin https://github.com/lanicenter/lanicenterproject.git 2>/dev/null || \
  git remote set-url origin https://github.com/lanicenter/lanicenterproject.git

# 2) Login once (browser/device code) — GitHub rejects account passwords
gh auth login
gh auth setup-git

# 3) Install timer (every 15 minutes)
sudo bash server/deploy/scripts/install-auto-update.sh
```

## Manual run

```bash
sudo bash scripts/server-auto-update.sh
# or only clean:
sudo bash scripts/server-auto-update.sh --clean-only
```

## What it does

1. `git fetch` + hard reset to `LANI_UPDATE_REF` (default `cursor/rename-sana-to-lani-f9e2`)
2. `npm ci` + `npm run build` in `server/`
3. `systemctl restart lanicenter-api`
4. Clean Flutter/Gradle junk, sync temp dirs, npm cache, apt cache, old journals

## What it never deletes

- `server/.env`, `secrets/`, `paths.env`
- `/var/lib/lanicenter` (live uploads/releases)
- Postgres data, cloudflared/caddy config

## Ops

```bash
systemctl status lanicenter-auto-update.timer
journalctl -u lanicenter-auto-update.service -n 80 --no-pager
sudo systemctl disable --now lanicenter-auto-update.timer   # stop auto
```
