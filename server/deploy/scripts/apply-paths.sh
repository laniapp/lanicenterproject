#!/usr/bin/env bash
# Install / refresh official systemd + passwordless root helpers for agents/ops.
#
# Canonical:
#   App:  /opt/lanicenter/server
#   Data: /var/lib/lanicenter
#
# Usage:
#   sudo /opt/lanicenter/server/deploy/scripts/apply-paths.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo $0"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
USER_NAME="${SUDO_USER:-adminuser}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
STATE_DIR="$USER_HOME/.local/share/lanicenter"

# Prefer official path; fall back to discovery.
if [ -f /opt/lanicenter/server/package.json ]; then
  ROOT=/opt/lanicenter/server
else
  sudo -u "$USER_NAME" bash -lc "source '$SCRIPT_DIR/load-paths.sh'; echo \"\$LANICENTER_SERVER_ROOT\"" >/tmp/lanicenter-discovered-root
  ROOT="$(cat /tmp/lanicenter-discovered-root)"
  rm -f /tmp/lanicenter-discovered-root
fi

DATA_ROOT=/var/lib/lanicenter
NODE_BIN="$(command -v node)"
UNIT=/etc/systemd/system/lanicenter-api.service
LEGACY_UNIT=/etc/systemd/system/lani-center-api.service
WRAPPER=/usr/local/bin/lanicenter-api
APPLY_WRAPPER=/usr/local/bin/lanicenter-apply-paths
MIGRATE="$ROOT/deploy/scripts/migrate-official-layout.sh"

if [ ! -f "$ROOT/.env" ]; then
  echo "Missing $ROOT/.env"
  exit 1
fi

echo "==> Official roots"
echo "    app:  $ROOT"
echo "    data: $DATA_ROOT"
echo "    user: $USER_NAME"

install -d -m 750 -o "$USER_NAME" -g "$USER_NAME" /opt/lanicenter "$ROOT" "$DATA_ROOT" \
  "$DATA_ROOT/uploads" "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff"
chmod 600 "$ROOT/.env" 2>/dev/null || true
chown "$USER_NAME:$USER_NAME" "$ROOT/.env" 2>/dev/null || true

# Symlinks for public/ media + releases
_link() {
  local link="$1" dst="$2"
  if [ -L "$link" ]; then
    [ "$(readlink -f "$link" 2>/dev/null || true)" = "$(readlink -f "$dst" 2>/dev/null || true)" ] && return 0
    rm -f "$link"
  elif [ -d "$link" ]; then
    rsync -a "$link/" "$dst/"
    rm -rf "$link"
  fi
  mkdir -p "$(dirname "$link")"
  ln -sfn "$dst" "$link"
  chown -h "$USER_NAME:$USER_NAME" "$link" 2>/dev/null || true
}
_link "$ROOT/public/uploads" "$DATA_ROOT/uploads"
_link "$ROOT/public/site/releases" "$DATA_ROOT/releases/site"
_link "$ROOT/public/seller/releases" "$DATA_ROOT/releases/seller"
_link "$ROOT/public/staff/releases" "$DATA_ROOT/releases/staff"

install -d -m 755 -o "$USER_NAME" -g "$USER_NAME" "$STATE_DIR"
ln -sfn "$ROOT" "$STATE_DIR/current-server"
chown -h "$USER_NAME:$USER_NAME" "$STATE_DIR/current-server" 2>/dev/null || true

echo "==> Installing launcher $WRAPPER"
if [ -f "$SCRIPT_DIR/lanicenter-api.sh" ]; then
  install -m 755 "$SCRIPT_DIR/lanicenter-api.sh" "$WRAPPER"
else
  cat >"$WRAPPER" <<EOF
#!/usr/bin/env bash
set -euo pipefail
ROOT="\$(readlink -f "$STATE_DIR/current-server")"
cd "\$ROOT"
exec $NODE_BIN dist/server.js
EOF
  chmod 755 "$WRAPPER"
fi

install -m 755 "$SCRIPT_DIR/apply-paths.sh" "$APPLY_WRAPPER"
chmod 755 "$SCRIPT_DIR/apply-paths.sh" "$MIGRATE" 2>/dev/null || true

echo "==> Writing hardened systemd unit $UNIT"
cat >"$UNIT" <<EOF
[Unit]
Description=Lani Center Storefront API (Node.js)
Documentation=https://api.lanicenter.com/api/health
After=network-online.target postgresql.service
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
Type=simple
User=$USER_NAME
Group=$USER_NAME
WorkingDirectory=$ROOT
ExecStart=$NODE_BIN dist/server.js
Restart=always
RestartSec=5
StandardOutput=journal
StandardError=journal
SyslogIdentifier=lanicenter-api
Environment=NODE_ENV=production
Environment=TZ=Asia/Baghdad
Environment=LANI_DATA_ROOT=$DATA_ROOT
Environment=LANICENTER_SERVER_ROOT=$ROOT
Environment=HOME=$USER_HOME
Environment=XDG_DATA_HOME=$USER_HOME/.local/share

NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$ROOT $DATA_ROOT /tmp
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
RestrictRealtime=true
RestrictNamespaces=true
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
EOF

# Alias legacy unit name → same hardened service (keeps old sudoers / scripts working)
cat >"$LEGACY_UNIT" <<EOF
[Unit]
Description=Lani Center Storefront API (legacy alias)
After=network-online.target

[Service]
Type=simple
User=$USER_NAME
Group=$USER_NAME
WorkingDirectory=$ROOT
ExecStart=$NODE_BIN dist/server.js
Restart=always
RestartSec=5
Environment=NODE_ENV=production
Environment=TZ=Asia/Baghdad
Environment=LANI_DATA_ROOT=$DATA_ROOT
Environment=LANICENTER_SERVER_ROOT=$ROOT
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$ROOT $DATA_ROOT /tmp

[Install]
WantedBy=multi-user.target
EOF

SYSTEMCTL="$(command -v systemctl)"
SUDOERS=/etc/sudoers.d/lanicenter-paths
echo "==> Passwordless root for $USER_NAME (agents + ops)"
cat >"$SUDOERS" <<EOF
# Lani Center — passwordless heal / lifecycle / official migrate (agents + Server Manager)
$USER_NAME ALL=(root) NOPASSWD: $WRAPPER, $APPLY_WRAPPER, $SCRIPT_DIR/apply-paths.sh, $MIGRATE
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL start lanicenter-api, $SYSTEMCTL start lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL stop lanicenter-api, $SYSTEMCTL stop lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL restart lanicenter-api, $SYSTEMCTL restart lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL reset-failed lanicenter-api, $SYSTEMCTL reset-failed lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL enable lanicenter-api, $SYSTEMCTL enable lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL status lanicenter-api, $SYSTEMCTL status lanicenter-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL start lani-center-api, $SYSTEMCTL start lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL stop lani-center-api, $SYSTEMCTL stop lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL restart lani-center-api, $SYSTEMCTL restart lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL reset-failed lani-center-api, $SYSTEMCTL reset-failed lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL enable lani-center-api, $SYSTEMCTL enable lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL status lani-center-api, $SYSTEMCTL status lani-center-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL start lanicenter-pos-api, $SYSTEMCTL start lanicenter-pos-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL stop lanicenter-pos-api, $SYSTEMCTL stop lanicenter-pos-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL restart lanicenter-pos-api, $SYSTEMCTL restart lanicenter-pos-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL status lanicenter-pos-api, $SYSTEMCTL status lanicenter-pos-api.service
$USER_NAME ALL=(root) NOPASSWD: $SYSTEMCTL daemon-reload
EOF
chmod 440 "$SUDOERS"
visudo -cf "$SUDOERS"

systemctl daemon-reload
systemctl enable lanicenter-api.service >/dev/null 2>&1 || true
# Prefer new unit; stop legacy alias if both would fight for :3010
systemctl stop lani-center-api.service 2>/dev/null || true
systemctl disable lani-center-api.service 2>/dev/null || true
if command -v fuser >/dev/null 2>&1; then
  fuser -k 3010/tcp 2>/dev/null || true
  sleep 1
fi
systemctl restart lanicenter-api.service
if systemctl list-unit-files lanicenter-pos-api.service 2>/dev/null | grep -q lanicenter-pos-api; then
  systemctl restart lanicenter-pos-api.service || true
fi

sleep 2
echo
systemctl --no-pager --full status lanicenter-api.service | head -20 || true
echo
echo "Health:"
curl -sS -m 5 -H 'Accept: application/json' "http://127.0.0.1:3010/api/health" | head -c 200 || true
echo
echo "Done. Agents can now: sudo -n systemctl restart lanicenter-api"
echo "                     sudo -n $APPLY_WRAPPER"
