#!/usr/bin/env bash
# Install systemd unit so Lani Center API starts on boot.
# Usage:
#   cd server
#   sudo ./deploy/scripts/install-autostart.sh

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo ./deploy/scripts/install-autostart.sh"
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DEPLOY="$ROOT/deploy"
USER_NAME="${SUDO_USER:-adminuser}"
HOME_DIR="$(getent passwd "$USER_NAME" | cut -d: -f6)"
CLOUDFLARED="$(command -v cloudflared || true)"
NODE_BIN="$(command -v node)"

# Prefer apply-paths.sh when paths.env exists (single source of truth after moves).
if [ -f "$ROOT/../paths.env" ] || [ -f "$ROOT/paths.env" ]; then
  echo "Detected paths.env — using apply-paths.sh"
  exec "$ROOT/deploy/scripts/apply-paths.sh"
fi

if [ ! -f "$ROOT/.env" ]; then
  echo "Missing $ROOT/.env — copy .env.example and fill values first."
  exit 1
fi

# Single env file for the whole server
ENV_FILE="$ROOT/.env"

# Ensure production build exists
sudo -u "$USER_NAME" bash -lc "cd '$ROOT' && npm run build"

# Resolve cloudflared path for optional tunnel nudge
if [ -z "$CLOUDFLARED" ]; then
  for candidate in /usr/local/bin/cloudflared /usr/bin/cloudflared "$HOME_DIR/.local/bin/cloudflared"; do
    if [ -x "$candidate" ]; then
      CLOUDFLARED="$candidate"
      break
    fi
  done
fi

# Prefer the move-safe wrapper unit (same as apply-paths.sh).
if [ -x "$ROOT/deploy/scripts/apply-paths.sh" ]; then
  echo "Delegating to apply-paths.sh (stable wrapper + hardened restart)"
  exec "$ROOT/deploy/scripts/apply-paths.sh"
fi

# Fallback legacy unit (hardcoded paths) if apply-paths is missing.
cat > /etc/systemd/system/lani-center-api.service <<EOF
[Unit]
Description=Lani Center Storefront API (Node.js)
After=network-online.target postgresql.service
Wants=network-online.target
Wants=postgresql.service
StartLimitIntervalSec=0

[Service]
Type=simple
User=$USER_NAME
Group=$USER_NAME
WorkingDirectory=$ROOT
EnvironmentFile=$ENV_FILE
Environment=NODE_ENV=production
ExecStartPre=/bin/bash -lc 'cd $ROOT && test -f dist/server.js || npm run build'
ExecStart=$NODE_BIN $ROOT/dist/server.js
Restart=always
RestartSec=3
KillMode=control-group
TimeoutStopSec=20
OOMPolicy=continue
StandardOutput=journal
StandardError=journal
SyslogIdentifier=lanicenter-api

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl reset-failed lani-center-api.service 2>/dev/null || true
systemctl enable lani-center-api.service
systemctl restart lani-center-api.service
echo "✓ lani-center-api enabled + started"

# Cloudflare tunnel for api.lanicenter.com — prefer the token-based cloudflared unit.
if systemctl list-unit-files cloudflared.service 2>/dev/null | grep -q cloudflared.service; then
  systemctl enable cloudflared.service >/dev/null 2>&1 || true
  systemctl start cloudflared.service >/dev/null 2>&1 || true
  echo "✓ cloudflared (Lani Center tunnel) started"
elif systemctl list-unit-files sana-center-tunnel.service 2>/dev/null | grep -q sana-center-tunnel.service; then
  # Pre-Lani unit — only start if it does not hardcode a missing tunnel name.
  if ! grep -q 'run sana-pos' /etc/systemd/system/sana-center-tunnel.service 2>/dev/null; then
    systemctl enable sana-center-tunnel.service >/dev/null 2>&1 || true
    systemctl start sana-center-tunnel.service >/dev/null 2>&1 || true
    echo "✓ pre-Lani tunnel unit started (migrate to cloudflared when possible)"
  else
    echo "⚠ pre-Lani tunnel unit is misconfigured — leaving cloudflared alone"
  fi
elif [ -n "$CLOUDFLARED" ] && [ -f "$HOME_DIR/.cloudflared/config.yml" ]; then
  cat > /etc/systemd/system/lani-center-tunnel.service <<EOF
[Unit]
Description=Lani Center Cloudflare Tunnel (api.lanicenter.com)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$USER_NAME
Group=$USER_NAME
ExecStart=$CLOUDFLARED tunnel --config $HOME_DIR/.cloudflared/config.yml run
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable lani-center-tunnel.service
  systemctl restart lani-center-tunnel.service
  echo "✓ lani-center-tunnel created + started"
else
  echo "⚠ Tunnel not installed (missing cloudflared unit / config)"
fi

echo
echo "Check status:"
echo "  systemctl status lani-center-api --no-pager"
echo "  curl -s http://127.0.0.1:3010/api/health"
echo
echo "After reboot, API should start automatically."
