#!/usr/bin/env bash
# Aggressive-but-safe cleanup for the Lani Center Linux host.
#
# Removes build junk, caches, old sync folders, temp deploys, and rotates logs.
# NEVER deletes:
#   - server/.env / secrets/ / paths.env
#   - /var/lib/lanicenter (releases, uploads, live data)
#   - Postgres data
#   - cloudflared / caddy config
#   - active server/dist (needed to serve traffic)
#
# Usage:
#   bash server/deploy/scripts/linux-host-optimize.sh
#   sudo bash server/deploy/scripts/linux-host-optimize.sh   # also apt + journal

set -euo pipefail

_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./load-paths.sh
source "$_HERE/load-paths.sh"

ROOT="$LANICENTER_PROJECT_ROOT"
echo "==> Optimize/clean host project: $ROOT"

prune_dir() {
  local d="$1"
  if [ -d "$d" ]; then
    echo "    rm -rf $d"
    rm -rf "$d"
  fi
}

prune_glob_old() {
  # $1=dir $2=glob $3=days
  local dir="$1" pattern="$2" days="$3"
  [ -d "$dir" ] || return 0
  find "$dir" -maxdepth 1 -name "$pattern" -mtime +"$days" -print -exec rm -rf {} + 2>/dev/null || true
}

# --- Project Flutter / Gradle junk (same as linux-clean.sh) ---
if [ -f "$_HERE/linux-clean.sh" ]; then
  bash "$_HERE/linux-clean.sh" || true
fi

# --- Extra project junk ---
prune_dir "$ROOT/_deploy_stage"
prune_dir "$ROOT/_recovery"
prune_dir "$ROOT/tmp"
prune_dir "$ROOT/tmp_upload"
prune_dir "$ROOT/desktop-out"
prune_dir "$ROOT/_sync_push"
prune_dir "$ROOT/_fullsync_pull"
prune_dir "$ROOT/_linux_buyer_sync"
prune_dir "$ROOT/_pc_buyer_pre_sync"

# Old offline copies / pre-move trees (keep if younger than 14 days)
prune_glob_old "$ROOT" "server.pre-official-*" 14
prune_glob_old "$ROOT" "*.tgz" 7
prune_glob_old /tmp "server-deploy*.tgz" 1
prune_glob_old /tmp "lani-*.apk" 3

# Nested node caches (not full node_modules — those are rebuilt by npm ci)
find "$ROOT/server" -type d -name '.cache' -path '*/node_modules/*' -prune -exec rm -rf {} + 2>/dev/null || true
find "$ROOT" -type d -name '.turbo' -prune -exec rm -rf {} + 2>/dev/null || true
find "$ROOT" -type d -name '.eslintcache' -prune -exec rm -rf {} + 2>/dev/null || true

# Stale log dumps in repo (not systemd journal)
find "$ROOT" -type f \( -name '*.log' -o -name 'npm-debug.log*' \) \
  ! -path '*/node_modules/*' ! -path '*/.git/*' \
  -mtime +7 -print -delete 2>/dev/null || true

# npm cache (user-level)
if command -v npm >/dev/null 2>&1; then
  echo "    npm cache clean --force"
  npm cache clean --force >/dev/null 2>&1 || true
fi

# Flutter / Gradle idle daemons
if command -v flutter >/dev/null 2>&1; then
  flutter clean >/dev/null 2>&1 || true
fi
for app in lanicenter lanicenter_supplier lanicenter_admin lanicenter_support; do
  if [ -f "$ROOT/$app/android/gradlew" ]; then
    (cd "$ROOT/$app/android" && ./gradlew --stop >/dev/null 2>&1) || true
  fi
done

# --- Host-level (needs root) ---
if [ "$(id -u)" -eq 0 ]; then
  echo "==> Host packages / journals"
  apt-get clean >/dev/null 2>&1 || true
  apt-get autoclean -y >/dev/null 2>&1 || true
  # Only remove packages that apt marks as unused (safe)
  DEBIAN_FRONTEND=noninteractive apt-get autoremove -y >/dev/null 2>&1 || true
  journalctl --vacuum-time=7d >/dev/null 2>&1 || true
  # Clear old crash reports
  find /var/crash -type f -mtime +14 -delete 2>/dev/null || true
  find /var/tmp -type f -mtime +7 -delete 2>/dev/null || true
else
  echo "==> Skipping apt/journal (re-run with sudo for full host clean)"
fi

echo "==> Disk snapshot"
df -h / /home 2>/dev/null | sed 's/^/    /' || true
du -sh "$ROOT" "$ROOT/server" 2>/dev/null | sed 's/^/    /' || true
if [ -d /var/lib/lanicenter ]; then
  du -sh /var/lib/lanicenter 2>/dev/null | sed 's/^/    /' || true
fi
echo "Done (optimize)."
