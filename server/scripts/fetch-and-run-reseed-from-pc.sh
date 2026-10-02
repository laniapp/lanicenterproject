#!/usr/bin/env bash
# Download catalog reseed pack from PC over Tailscale and run full re-seed.
# Usage (Linux):
#   cd ~/Documents/flutterprojects/lanicenterproject/server
#   bash scripts/fetch-and-run-reseed-from-pc.sh
# Optional: PC_TAILSCALE_IP=100.88.218.37 PACK_PORT=8765 bash scripts/fetch-and-run-reseed-from-pc.sh
set -euo pipefail

ROOT="${LANI_SERVER_ROOT:-$HOME/Documents/flutterprojects/lanicenterproject/server}"
PC_IP="${PC_TAILSCALE_IP:-100.88.218.37}"
PACK_PORT="${PACK_PORT:-8765}"
PACK_URL="http://${PC_IP}:${PACK_PORT}/lani-catalog-reseed-pack.tgz"
TMP="/tmp/lani-catalog-reseed-pack.tgz"

cd "$ROOT"
echo "==> fetch pack from PC: $PACK_URL"
curl -fsSL -o "$TMP" "$PACK_URL"
echo "==> extract into $ROOT"
tar xzf "$TMP"
chmod +x RUN-RESEED-DIVERSE-CATALOG.sh scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
echo "==> starting reseed (log: tmp/reseed-diverse.log)"
mkdir -p tmp
exec bash RUN-RESEED-DIVERSE-CATALOG.sh 2>&1 | tee tmp/reseed-diverse.log
