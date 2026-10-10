#!/usr/bin/env bash
# Install lanicenter-pos-api systemd unit (no separate POS tunnel — use api.lanicenter.com/api/pos).
# Usage:
#   cd server/pos-api
#   sudo ./deploy/scripts/install-autostart.sh

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo ./deploy/scripts/install-autostart.sh"
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DEPLOY="$ROOT/deploy"
USER_NAME="${SUDO_USER:-adminuser}"

if [ ! -f "$DEPLOY/.env" ]; then
  if [ -f "$DEPLOY/.env.example" ]; then
    echo "Missing $DEPLOY/.env — copy from .env.example and fill values first."
  else
    echo "Missing $DEPLOY/.env"
  fi
  exit 1
fi

sudo -u "$USER_NAME" bash -lc "cd '$ROOT' && npm run build"

cat > /etc/systemd/system/lanicenter-pos-api.service <<EOF
[Unit]
Description=Lani Center POS Sync API (NestJS)
After=network-online.target postgresql.service
Wants=network-online.target
Wants=postgresql.service

[Service]
Type=simple
User=$USER_NAME
Group=$USER_NAME
WorkingDirectory=$ROOT
EnvironmentFile=$DEPLOY/.env
ExecStartPre=/bin/bash -lc 'cd $ROOT && test -f dist/main.js || npm run build'
ExecStart=$(command -v node) $ROOT/dist/main.js
Restart=always
RestartSec=5
StartLimitIntervalSec=60
StartLimitBurst=10

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable lanicenter-pos-api.service
systemctl restart lanicenter-pos-api.service

# Retire pre-Lani systemd units if still present (POS now lives under lanicenterproject).
for legacy in sana-center-api sana-center-tunnel; do
  if systemctl list-unit-files "${legacy}.service" 2>/dev/null | grep -q "${legacy}.service"; then
    systemctl stop "${legacy}.service" 2>/dev/null || true
    systemctl disable "${legacy}.service" 2>/dev/null || true
    systemctl mask "${legacy}.service" 2>/dev/null || true
    echo "✓ masked legacy ${legacy}"
  fi
done

echo "✓ lanicenter-pos-api enabled + started"
echo
echo "Check:"
echo "  systemctl status lanicenter-pos-api --no-pager"
echo "  curl -s http://127.0.0.1:3000/health"
echo "  curl -s -H 'Accept: application/json' http://127.0.0.1:3010/api/pos/health"
echo
echo "Cloud sync URL for supplier POS: https://api.lanicenter.com/api/pos"
