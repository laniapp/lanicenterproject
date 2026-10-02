#!/usr/bin/env bash
# One-time (or idempotent) Linux storage layout for Lani Center.
#
# Canonical writable root (outside git):
#   /var/lib/lanicenter/
#     uploads/          product images, avatars, brand, org videos
#     releases/site/    buyer .apk .exe .deb + version JSON
#     releases/seller/  supplier builds
#     releases/staff/   admin builds
#
# Repo keeps static HTML/CSS under server/public/{site,seller,staff}.
# Heavy binaries + uploads live under /var/lib/lanicenter (symlinked in).
#
# Usage (on Linux):
#   bash server/deploy/scripts/setup-linux-storage.sh

set -euo pipefail

_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./load-paths.sh
source "$_HERE/load-paths.sh"

DATA_ROOT="${LANI_DATA_ROOT:-}"
if [ -z "$DATA_ROOT" ]; then
  if [ "$(id -u)" -eq 0 ]; then
    DATA_ROOT="/var/lib/lanicenter"
  elif [ -d /var/lib/lanicenter ] && [ -w /var/lib/lanicenter ]; then
    DATA_ROOT="/var/lib/lanicenter"
  else
    DATA_ROOT="${HOME}/lanicenter-data"
  fi
fi
SERVER="$LANICENTER_SERVER_ROOT"
USER_NAME="${SUDO_USER:-$(id -un)}"

echo "==> Lani storage setup"
echo "    project: $LANICENTER_PROJECT_ROOT"
echo "    server:  $SERVER"
echo "    data:    $DATA_ROOT"

if [ ! -d "$SERVER/public" ]; then
  echo "ERROR: server/public missing at $SERVER" >&2
  exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
  install -d -m 750 -o "$USER_NAME" -g "$USER_NAME" "$DATA_ROOT"
else
  mkdir -p "$DATA_ROOT"
  chmod 750 "$DATA_ROOT" 2>/dev/null || true
fi

install -d -m 750 "$DATA_ROOT/uploads" "$DATA_ROOT/uploads/organizations" \
  "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff" 2>/dev/null \
  || mkdir -p "$DATA_ROOT/uploads/organizations" "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff"

_move_tree() {
  local link="$1" dst="$2"
  [ -e "$link" ] || mkdir -p "$(dirname "$link")"
  if [ -L "$link" ]; then
    local target
    target="$(readlink -f "$link" 2>/dev/null || readlink "$link")"
    if [ "$target" = "$dst" ]; then
      echo "    ok $link -> $dst"
      return 0
    fi
    rm -f "$link"
  elif [ -d "$link" ]; then
    echo "    migrate $link -> $dst"
    mkdir -p "$dst"
    rsync -a "$link/" "$dst/"
    rm -rf "$link"
  fi
  ln -sfn "$dst" "$link"
}

echo "==> Migrating uploads + releases into $DATA_ROOT"
_move_tree "$SERVER/public/uploads" "$DATA_ROOT/uploads"
_move_tree "$SERVER/public/site/releases" "$DATA_ROOT/releases/site"
_move_tree "$SERVER/public/seller/releases" "$DATA_ROOT/releases/seller"
_move_tree "$SERVER/public/staff/releases" "$DATA_ROOT/releases/staff"

# Harden: no world read on tenant media tree (API serves signed URLs).
chmod 750 "$DATA_ROOT" "$DATA_ROOT/uploads" "$DATA_ROOT/releases" \
  "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff" 2>/dev/null || true
find "$DATA_ROOT/uploads" -type d -exec chmod 750 {} + 2>/dev/null || true
find "$DATA_ROOT/uploads" -type f -exec chmod 640 {} + 2>/dev/null || true

# Persist LANI_DATA_ROOT for API + deploy scripts.
ENV_FILE="$SERVER/.env"
if [ -f "$ENV_FILE" ]; then
  if grep -q '^LANI_DATA_ROOT=' "$ENV_FILE" 2>/dev/null; then
    sed -i "s|^LANI_DATA_ROOT=.*|LANI_DATA_ROOT=$DATA_ROOT|" "$ENV_FILE"
  else
    printf '\n# Writable media + release storage (outside git)\nLANI_DATA_ROOT=%s\n' "$DATA_ROOT" >>"$ENV_FILE"
  fi
fi

PATHS_FILE="$LANICENTER_PROJECT_ROOT/paths.env"
if [ -f "$PATHS_FILE" ]; then
  if grep -q '^LANI_DATA_ROOT=' "$PATHS_FILE" 2>/dev/null; then
    sed -i "s|^LANI_DATA_ROOT=.*|LANI_DATA_ROOT=$DATA_ROOT|" "$PATHS_FILE"
  else
    printf 'LANI_DATA_ROOT=%s\n' "$DATA_ROOT" >>"$PATHS_FILE"
  fi
fi

echo "==> Storage ready"
ls -la "$SERVER/public/uploads" "$SERVER/public/site/releases" 2>/dev/null || true
du -sh "$DATA_ROOT"/* 2>/dev/null || true
echo "Done. Restart API: sudo systemctl restart lani-center-api"
