#!/usr/bin/env bash
# Start Lani Center API with Node.js (loads .env safely).
# Usage: ./server/deploy/scripts/start-api.sh
# Dev:   ./server/deploy/scripts/start-api.sh --dev

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

_load_env_file() {
  local file="$1"
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
      local key="${BASH_REMATCH[1]}"
      local val="${BASH_REMATCH[2]}"
      if [[ "$val" =~ ^\"(.*)\"$ ]]; then val="${BASH_REMATCH[1]}"; fi
      if [[ "$val" =~ ^\'(.*)\'$ ]]; then val="${BASH_REMATCH[1]}"; fi
      export "$key=$val"
    fi
  done <"$file"
}

_load_env_file "$ROOT/.env"

export PORT="${PORT:-3010}"
export NODE_ENV="${NODE_ENV:-production}"

MODE="${1:-}"
if [ "$MODE" = "--dev" ] || [ "$MODE" = "dev" ]; then
  export NODE_ENV=development
  export LANI_SIDE="${LANI_SIDE:-work}"
  echo "Starting Lani Center API in watch mode on :${PORT} (${LANI_SIDE})"
  exec npm run dev
fi

export LANI_SIDE=public

if [ ! -f dist/server.js ]; then
  echo "dist/server.js missing — building…"
  npm run build
fi

echo "Starting Lani Center API (Node.js) on :${PORT}"
exec node dist/server.js
