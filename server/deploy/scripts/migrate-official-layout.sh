#!/usr/bin/env bash
# Migrate Lani Center API + writable data to official Linux paths.
#
# App:   /opt/lanicenter/server
# Data:  /var/lib/lanicenter/{uploads,releases}
#
# Hardenings:
#   - 750 on app/data trees (no world access)
#   - 600 on .env secrets
#   - uploads 640 files / 750 dirs
#   - systemd hardening (PrivateTmp, NoNewPrivileges, ProtectSystem=…)
#
# Usage (on Linux, once):
#   sudo bash server/deploy/scripts/migrate-official-layout.sh
#
# Or from the copied script:
#   sudo bash /tmp/migrate-official-layout.sh

set -euo pipefail

APP_ROOT="/opt/lanicenter"
SERVER_NEW="$APP_ROOT/server"
DATA_ROOT="/var/lib/lanicenter"
RUN_USER="${SUDO_USER:-adminuser}"
RUN_GROUP="$(id -gn "$RUN_USER" 2>/dev/null || echo "$RUN_USER")"

OLD_SERVER_CANDIDATES=(
  "/home/${RUN_USER}/Documents/flutterprojects/lanicenterproject/server"
  "/home/${RUN_USER}/lanicenterproject/server"
  "/home/${RUN_USER}/.local/share/lanicenter/current-server"
)

OLD_DATA_CANDIDATES=(
  "/home/${RUN_USER}/lanicenter-data"
)

if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: run as root (sudo bash $0)" >&2
  exit 1
fi

resolve_old_server() {
  local c
  for c in "${OLD_SERVER_CANDIDATES[@]}"; do
    if [ -L "$c" ]; then
      c="$(readlink -f "$c" || true)"
    fi
    if [ -f "${c}/package.json" ] && [ -d "${c}/public" ]; then
      echo "$c"
      return 0
    fi
  done
  return 1
}

resolve_old_data() {
  local c
  for c in "${OLD_DATA_CANDIDATES[@]}"; do
    if [ -d "$c" ]; then
      echo "$c"
      return 0
    fi
  done
  return 1
}

OLD_SERVER="$(resolve_old_server || true)"
if [ -z "${OLD_SERVER:-}" ]; then
  if [ -f "$SERVER_NEW/package.json" ]; then
    OLD_SERVER="$SERVER_NEW"
    echo "==> App already at $SERVER_NEW"
  else
    echo "ERROR: could not find existing server tree" >&2
    exit 1
  fi
fi

echo "==> Official layout migration"
echo "    user:   $RUN_USER:$RUN_GROUP"
echo "    from:   $OLD_SERVER"
echo "    app:    $SERVER_NEW"
echo "    data:   $DATA_ROOT"

install -d -m 750 -o "$RUN_USER" -g "$RUN_GROUP" "$APP_ROOT" "$DATA_ROOT"
install -d -m 750 -o "$RUN_USER" -g "$RUN_GROUP" \
  "$DATA_ROOT/uploads" "$DATA_ROOT/uploads/organizations" \
  "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff"

# --- Move / sync app ---
if [ "$(readlink -f "$OLD_SERVER")" != "$(readlink -f "$SERVER_NEW" 2>/dev/null || true)" ]; then
  echo "==> Syncing server tree -> $SERVER_NEW"
  install -d -m 750 -o "$RUN_USER" -g "$RUN_GROUP" "$SERVER_NEW"
  rsync -a --delete \
    --exclude 'deploy/mail/snappymail-data' \
    --exclude 'deploy/mail/state' \
    "$OLD_SERVER/" "$SERVER_NEW/"
  chown -R "$RUN_USER:$RUN_GROUP" "$SERVER_NEW"
fi

# --- Merge home data root into /var/lib ---
OLD_DATA="$(resolve_old_data || true)"
if [ -n "${OLD_DATA:-}" ] && [ "$(readlink -f "$OLD_DATA")" != "$(readlink -f "$DATA_ROOT")" ]; then
  echo "==> Merging $OLD_DATA -> $DATA_ROOT"
  rsync -a "$OLD_DATA/" "$DATA_ROOT/"
fi

# Also migrate any non-symlink uploads/releases still inside the server tree
_move_into_data() {
  local link="$1" dst="$2"
  if [ -L "$link" ]; then
    local target
    target="$(readlink -f "$link" 2>/dev/null || true)"
    if [ "$target" = "$dst" ]; then
      echo "    ok $link -> $dst"
      return 0
    fi
    rm -f "$link"
  elif [ -d "$link" ]; then
    echo "    migrate $link -> $dst"
    rsync -a "$link/" "$dst/"
    rm -rf "$link"
  fi
  ln -sfn "$dst" "$link"
  chown -h "$RUN_USER:$RUN_GROUP" "$link" 2>/dev/null || true
}

echo "==> Symlinking uploads + releases into data root"
_move_into_data "$SERVER_NEW/public/uploads" "$DATA_ROOT/uploads"
_move_into_data "$SERVER_NEW/public/site/releases" "$DATA_ROOT/releases/site"
_move_into_data "$SERVER_NEW/public/seller/releases" "$DATA_ROOT/releases/seller"
_move_into_data "$SERVER_NEW/public/staff/releases" "$DATA_ROOT/releases/staff"

# --- Harden permissions ---
echo "==> Hardening permissions"
chmod 750 "$APP_ROOT" "$SERVER_NEW" "$DATA_ROOT"
chmod 750 "$DATA_ROOT/uploads" "$DATA_ROOT/releases" \
  "$DATA_ROOT/releases/site" "$DATA_ROOT/releases/seller" "$DATA_ROOT/releases/staff"
find "$DATA_ROOT/uploads" -type d -exec chmod 750 {} + 2>/dev/null || true
find "$DATA_ROOT/uploads" -type f -exec chmod 640 {} + 2>/dev/null || true
chown -R "$RUN_USER:$RUN_GROUP" "$DATA_ROOT"

if [ -f "$SERVER_NEW/.env" ]; then
  chmod 600 "$SERVER_NEW/.env"
  chown "$RUN_USER:$RUN_GROUP" "$SERVER_NEW/.env"
  if grep -q '^LANI_DATA_ROOT=' "$SERVER_NEW/.env" 2>/dev/null; then
    sed -i "s|^LANI_DATA_ROOT=.*|LANI_DATA_ROOT=$DATA_ROOT|" "$SERVER_NEW/.env"
  else
    printf '\n# Writable media + release storage (outside git)\nLANI_DATA_ROOT=%s\n' "$DATA_ROOT" >>"$SERVER_NEW/.env"
  fi
  if grep -q '^LANICENTER_SERVER_ROOT=' "$SERVER_NEW/.env" 2>/dev/null; then
    sed -i "s|^LANICENTER_SERVER_ROOT=.*|LANICENTER_SERVER_ROOT=$SERVER_NEW|" "$SERVER_NEW/.env"
  else
    printf 'LANICENTER_SERVER_ROOT=%s\n' "$SERVER_NEW" >>"$SERVER_NEW/.env"
  fi
fi

if [ -f "$SERVER_NEW/pos-api/deploy/.env" ]; then
  chmod 600 "$SERVER_NEW/pos-api/deploy/.env"
  chown "$RUN_USER:$RUN_GROUP" "$SERVER_NEW/pos-api/deploy/.env"
fi

# --- systemd units ---
echo "==> Installing systemd units"
cat >/etc/systemd/system/lanicenter-api.service <<EOF
[Unit]
Description=Lani Center Storefront API (Node.js)
Documentation=https://api.lanicenter.com/api/health
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
User=$RUN_USER
Group=$RUN_GROUP
WorkingDirectory=$SERVER_NEW
ExecStart=/usr/bin/node dist/server.js
Restart=always
RestartSec=5
StandardOutput=journal
StandardError=journal
SyslogIdentifier=lanicenter-api
Environment=NODE_ENV=production
Environment=TZ=Asia/Baghdad
Environment=LANI_DATA_ROOT=$DATA_ROOT
Environment=LANICENTER_SERVER_ROOT=$SERVER_NEW

# Hardening — limit blast radius if the process is compromised
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$SERVER_NEW $DATA_ROOT /tmp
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

if [ -f "$SERVER_NEW/pos-api/dist/main.js" ] || [ -d "$SERVER_NEW/pos-api" ]; then
  cat >/etc/systemd/system/lanicenter-pos-api.service <<EOF
[Unit]
Description=Lani Center POS Sync API (NestJS)
After=network-online.target postgresql.service
Wants=network-online.target
Wants=postgresql.service

[Service]
Type=simple
User=$RUN_USER
Group=$RUN_GROUP
WorkingDirectory=$SERVER_NEW/pos-api
EnvironmentFile=-$SERVER_NEW/pos-api/deploy/.env
Environment=LANI_DATA_ROOT=$DATA_ROOT
ExecStartPre=/bin/bash -lc 'cd $SERVER_NEW/pos-api && test -f dist/main.js || npm run build'
ExecStart=/usr/bin/node $SERVER_NEW/pos-api/dist/main.js
Restart=always
RestartSec=5
StartLimitIntervalSec=60
StartLimitBurst=10
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$SERVER_NEW $DATA_ROOT /tmp

[Install]
WantedBy=multi-user.target
EOF
fi

# Stable pointer for adminuser tooling
install -d -m 755 -o "$RUN_USER" -g "$RUN_GROUP" "/home/$RUN_USER/.local/share/lanicenter"
ln -sfn "$SERVER_NEW" "/home/$RUN_USER/.local/share/lanicenter/current-server"
chown -h "$RUN_USER:$RUN_GROUP" "/home/$RUN_USER/.local/share/lanicenter/current-server" 2>/dev/null || true

# Leave a breadcrumb at the old Documents path (symlink, not a second copy)
OLD_PARENT="$(dirname "$OLD_SERVER")"
if [ "$(readlink -f "$OLD_SERVER" 2>/dev/null || true)" != "$(readlink -f "$SERVER_NEW")" ]; then
  if [ -d "$OLD_SERVER" ] && [ ! -L "$OLD_SERVER" ]; then
    BACKUP="${OLD_SERVER}.pre-official-$(date +%Y%m%d)"
    echo "==> Moving old tree aside -> $BACKUP (keeping symlink at old path)"
    mv "$OLD_SERVER" "$BACKUP"
    ln -sfn "$SERVER_NEW" "$OLD_SERVER"
    chown -h "$RUN_USER:$RUN_GROUP" "$OLD_SERVER" 2>/dev/null || true
  elif [ ! -e "$OLD_SERVER" ]; then
    mkdir -p "$OLD_PARENT"
    ln -sfn "$SERVER_NEW" "$OLD_SERVER"
    chown -h "$RUN_USER:$RUN_GROUP" "$OLD_SERVER" 2>/dev/null || true
  fi
fi

# Home data dir becomes a pointer so old scripts keep working
if [ -n "${OLD_DATA:-}" ] && [ ! -L "${OLD_DATA}" ] && [ -d "${OLD_DATA}" ]; then
  BACKUP_DATA="${OLD_DATA}.pre-official-$(date +%Y%m%d)"
  echo "==> Moving old data aside -> $BACKUP_DATA"
  mv "$OLD_DATA" "$BACKUP_DATA"
  ln -sfn "$DATA_ROOT" "$OLD_DATA"
  chown -h "$RUN_USER:$RUN_GROUP" "$OLD_DATA" 2>/dev/null || true
elif [ ! -e "/home/$RUN_USER/lanicenter-data" ]; then
  ln -sfn "$DATA_ROOT" "/home/$RUN_USER/lanicenter-data"
  chown -h "$RUN_USER:$RUN_GROUP" "/home/$RUN_USER/lanicenter-data" 2>/dev/null || true
fi

systemctl daemon-reload
systemctl enable lanicenter-api.service >/dev/null 2>&1 || true
systemctl restart lanicenter-api.service
if systemctl list-unit-files lanicenter-pos-api.service 2>/dev/null | grep -q lanicenter-pos-api; then
  systemctl enable lanicenter-pos-api.service >/dev/null 2>&1 || true
  systemctl restart lanicenter-pos-api.service || true
fi

sleep 2
echo "==> Health"
curl -sf -H 'Accept: application/json' http://127.0.0.1:3010/api/health | head -c 200 || echo "(health check failed — check: journalctl -u lanicenter-api -n 50)"
echo
echo "==> Done"
echo "    App:  $SERVER_NEW"
echo "    Data: $DATA_ROOT (mode 750, owner $RUN_USER)"
echo "    Env:  $SERVER_NEW/.env (mode 600)"
ls -ld "$APP_ROOT" "$SERVER_NEW" "$DATA_ROOT" "$SERVER_NEW/.env" 2>/dev/null || true
ls -la "$SERVER_NEW/public/uploads" "$SERVER_NEW/public/site/releases" 2>/dev/null || true
