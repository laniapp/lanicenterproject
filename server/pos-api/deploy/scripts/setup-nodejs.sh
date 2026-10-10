#!/usr/bin/env bash
# One-time / update setup for Lani Center POS API on Node.js (no Docker).
# Usage: from repo → ./server/deploy/scripts/setup-nodejs.sh

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

echo "==> Lani Center POS API — Node.js setup"
echo "    root: $ROOT"

if ! command -v node >/dev/null 2>&1; then
  echo "ERROR: Node.js not found. Install Node 20+ (e.g. nodesource or nvm)."
  exit 1
fi
if ! command -v npm >/dev/null 2>&1; then
  echo "ERROR: npm not found."
  exit 1
fi

NODE_MAJOR=$(node -p "process.versions.node.split('.')[0]")
if [ "$NODE_MAJOR" -lt 18 ]; then
  echo "ERROR: Need Node.js 18+ (found $(node -v))."
  exit 1
fi

if [ ! -f deploy/.env ]; then
  cp deploy/.env.example deploy/.env
  echo "Created deploy/.env — edit passwords / JWT_SECRET / TUNNEL_TOKEN before production."
else
  echo "deploy/.env already exists"
fi

echo "==> npm install"
npm install

echo "==> npm run build"
npm run build

mkdir -p uploads backups

echo ""
echo "Next:"
echo "  1. Install PostgreSQL on this machine (if needed) and create DB/user from deploy/.env"
echo "  2. Edit deploy/.env (POSTGRES_PASSWORD, JWT_SECRET, TUNNEL_TOKEN, PUBLIC_API_URL)"
echo "  3. Start API:  ./deploy/scripts/start-api.sh"
echo "     or:         npm run start:prod"
echo "  4. Tunnel:     (none for POS — use api.lanicenter.com/api/pos via main cloudflared)"
echo "  5. Health:     PUBLIC_API_URL=https://api.lanicenter.com/api/pos ./deploy/scripts/healthcheck.sh"
