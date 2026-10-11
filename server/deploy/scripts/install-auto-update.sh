#!/usr/bin/env bash
# Install systemd timer: auto-pull project updates + clean junk on the Linux host.
#
# Usage (on lanicenter):
#   cd /home/adminuser/Documents/flutterprojects/lanicenterproject
#   sudo bash server/deploy/scripts/install-auto-update.sh
#
# Optional env before install:
#   LANI_UPDATE_REF=cursor/rename-sana-to-lani-f9e2
#   LANI_UPDATE_EVERY=15min   # systemd OnUnitActiveSec (15min, 1h, …)

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo bash server/deploy/scripts/install-auto-update.sh"
  exit 1
fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_ROOT="$(cd "$HERE/../.." && pwd)"
PROJECT_ROOT="$(cd "$SERVER_ROOT/.." && pwd)"
UPDATE_SH="$PROJECT_ROOT/scripts/server-auto-update.sh"
REF="${LANI_UPDATE_REF:-cursor/rename-sana-to-lani-f9e2}"
EVERY="${LANI_UPDATE_EVERY:-15min}"
RUN_USER="${SUDO_USER:-adminuser}"

if [ ! -f "$UPDATE_SH" ]; then
  echo "ERROR: missing $UPDATE_SH — pull latest code first."
  exit 1
fi
chmod +x "$UPDATE_SH"
chmod +x "$SERVER_ROOT/deploy/scripts/linux-host-optimize.sh" 2>/dev/null || true
chmod +x "$SERVER_ROOT/deploy/scripts/linux-clean.sh" 2>/dev/null || true

UNIT_DIR=/etc/systemd/system
SERVICE="$UNIT_DIR/lanicenter-auto-update.service"
TIMER="$UNIT_DIR/lanicenter-auto-update.timer"

cat >"$SERVICE" <<EOF
[Unit]
Description=Lani Center auto update + host clean
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
User=root
WorkingDirectory=$PROJECT_ROOT
Environment=LANI_PROJECT_ROOT=$PROJECT_ROOT
Environment=LANI_UPDATE_REF=$REF
Environment=HOME=$(getent passwd "$RUN_USER" | cut -d: -f6)
# Prefer the interactive user's gh credentials when present
Environment=XDG_CONFIG_HOME=$(getent passwd "$RUN_USER" | cut -d: -f6)/.config
ExecStart=/bin/bash $UPDATE_SH
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7

[Install]
WantedBy=multi-user.target
EOF

cat >"$TIMER" <<EOF
[Unit]
Description=Run Lani Center auto update every $EVERY

[Timer]
OnBootSec=3min
OnUnitActiveSec=$EVERY
AccuracySec=1min
Persistent=true
Unit=lanicenter-auto-update.service

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable --now lanicenter-auto-update.timer
systemctl start lanicenter-auto-update.service || true

echo "==> Installed"
systemctl status lanicenter-auto-update.timer --no-pager -l || true
echo
echo "Manual run:  sudo systemctl start lanicenter-auto-update.service"
echo "Logs:        journalctl -u lanicenter-auto-update.service -n 80 --no-pager"
echo "Disable:     sudo systemctl disable --now lanicenter-auto-update.timer"
echo
echo "NOTE: git fetch needs GitHub auth on this machine once:"
echo "  sudo -u $RUN_USER gh auth login"
echo "  sudo -u $RUN_USER gh auth setup-git"
