#!/usr/bin/env bash
# Start NestJS API with Node.js (loads deploy/.env).
# Usage: ./server/deploy/scripts/start-api.sh
# Dev:   ./server/deploy/scripts/start-api.sh --dev

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

ENV_FILE="$ROOT/deploy/.env"
if [ ! -f "$ENV_FILE" ]; then
  echo "Missing $ENV_FILE — run ./deploy/scripts/setup-nodejs.sh first"
  exit 1
fi

# Export KEY=VALUE from .env (skip comments / blanks)
set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

# Build DATABASE_URL if only POSTGRES_* parts are set
if [ -z "${DATABASE_URL:-}" ] && [ -n "${POSTGRES_USER:-}" ] && [ -n "${POSTGRES_PASSWORD:-}" ] && [ -n "${POSTGRES_DB:-}" ]; then
  HOST="${POSTGRES_HOST:-127.0.0.1}"
  PORT_DB="${POSTGRES_PORT:-5432}"
  export DATABASE_URL="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@${HOST}:${PORT_DB}/${POSTGRES_DB}"
fi

export PORT="${PORT:-3000}"
export NODE_ENV="${NODE_ENV:-production}"

mkdir -p uploads backups

MODE="${1:-}"
if [ "$MODE" = "--dev" ] || [ "$MODE" = "dev" ]; then
  echo "Starting API in watch mode on :${PORT}"
  exec npm run start:dev
fi

if [ ! -f dist/main.js ]; then
  echo "dist/main.js missing — building…"
  npm run build
fi

echo "Starting Lani Center POS API (Node.js) on :${PORT}"
exec node dist/main.js
