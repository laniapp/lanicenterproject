#!/usr/bin/env bash
# Start Docker + Lani Center Support (Chatwoot). Needs sudo once for dockerd.
set -euo pipefail
cd "$(dirname "$0")/.."
echo "Starting Docker daemon…"
sudo systemctl start docker
sleep 2
docker info >/dev/null
chmod +x scripts/*.sh 2>/dev/null || true
bash scripts/start.sh
echo
echo "Probe: $(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 http://127.0.0.1:3020/ || echo fail)"
echo "BFF:   $(curl -sS --max-time 5 -X POST http://127.0.0.1:3010/api/support/chat/session -H 'Content-Type: application/json' -d '{}' | head -c 120)"
