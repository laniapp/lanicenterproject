#!/usr/bin/env bash
# Stable API launcher — installed once to /usr/local/bin/lanicenter-api.
# Resolves the real server root via ~/.local/share/lanicenter/current-server
# (auto-updated whenever load-paths.sh runs). Survives folder moves.
set -euo pipefail

STATE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/lanicenter"
LINK="$STATE_DIR/current-server"

# If the symlink is missing, try to refresh it from this script's sibling tree
# when running from the repo copy; otherwise fail clearly.
if [ ! -e "$LINK" ]; then
  HERE="$(cd "$(dirname "$0")" && pwd)"
  if [ -f "$HERE/load-paths.sh" ]; then
    # shellcheck source=./load-paths.sh
    source "$HERE/load-paths.sh"
  fi
fi

if [ ! -e "$LINK" ]; then
  echo "lanicenter-api: missing $LINK — open Server Manager once or run start-api.sh" >&2
  exit 1
fi

ROOT="$(readlink -f "$LINK")"
if [ ! -f "$ROOT/package.json" ] || [ ! -d "$ROOT/public" ]; then
  echo "lanicenter-api: broken server link → $ROOT" >&2
  exit 1
fi

cd "$ROOT"
export LANICENTER_SERVER_ROOT="$ROOT"
if [ -f "$STATE_DIR/project-root.txt" ]; then
  export LANICENTER_PROJECT_ROOT="$(cat "$STATE_DIR/project-root.txt")"
fi

# Load server/.env into the process (systemd EnvironmentFile may be stale after move).
if [ -f "$ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT/.env"
  set +a
fi

export PORT="${PORT:-3010}"
export NODE_ENV="${NODE_ENV:-production}"
export LANICENTER_SERVER_ROOT="$ROOT"

NODE_BIN="$(command -v node)"
if [ ! -f "$ROOT/dist/server.js" ]; then
  echo "lanicenter-api: building dist…" >&2
  npm run build
fi

exec "$NODE_BIN" "$ROOT/dist/server.js"
