#!/usr/bin/env bash
# Run Cloudflare Tunnel (api.lanicenter.com → http://127.0.0.1:3010)
# Usage: ./server/deploy/scripts/start-tunnel.sh

set -euo pipefail

if ! command -v cloudflared >/dev/null 2>&1; then
  echo "ERROR: cloudflared not found."
  exit 1
fi

CFG="${HOME}/.cloudflared/config.yml"
if [ ! -f "$CFG" ]; then
  echo "ERROR: missing $CFG"
  exit 1
fi

echo "Starting Cloudflare tunnel → api.lanicenter.com → http://127.0.0.1:3010"
echo "Make sure the API is running first: ./deploy/scripts/start-api.sh"
exec cloudflared tunnel --config "$CFG" run
