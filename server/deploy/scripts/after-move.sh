#!/usr/bin/env bash
# Run this FROM the new server/ location after you move the folder.
# Usage:  cd /new/path/to/server && ./deploy/scripts/after-move.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

echo "==> Server root: $ROOT"

if [ ! -f .env ]; then
  echo "Missing .env — copy .env.example and fill values first."
  exit 1
fi

# Keep FCM path portable (relative to server WorkingDirectory)
if grep -q '^FCM_SERVICE_ACCOUNT_FILE=' .env; then
  sed -i 's|^FCM_SERVICE_ACCOUNT_FILE=.*|FCM_SERVICE_ACCOUNT_FILE=secrets/firebase-adminsdk.json|' .env
fi

echo "==> npm install + prisma generate + build"
npm install
npx prisma generate
npm run build

echo "==> Desktop shortcut (paths for this location)"
bash "$ROOT/deploy/scripts/install-desktop-shortcut.sh"

echo
echo "Done. Next (needs sudo — rewrites systemd to this path):"
echo "  sudo $ROOT/deploy/scripts/install-autostart.sh"
echo
echo "If Flutter still uses sibling helpers, set:"
echo "  export LANICENTER_SERVER_ROOT=$ROOT"
echo
echo "Then verify:"
echo "  curl -s http://127.0.0.1:3010/api/health"
