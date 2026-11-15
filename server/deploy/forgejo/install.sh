#!/usr/bin/env bash
# Install / refresh private Forgejo under /opt/lanicenter/forgejo
set -euo pipefail

DEST="${FORGEJO_DEST:-/opt/lanicenter/forgejo}"
SRC="$(cd "$(dirname "$0")" && pwd)"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run as root (or: sudo $0)" >&2
  exit 1
fi

mkdir -p "$DEST" /var/lib/lanicenter/backups/forgejo
cp -a "$SRC/docker-compose.yml" "$DEST/"
cp -a "$SRC/backup.sh" "$DEST/"
cp -a "$SRC/start.sh" "$DEST/"
chmod +x "$DEST/backup.sh" "$DEST/start.sh"

if [[ ! -f "$DEST/.env" ]]; then
  cp "$SRC/.env.example" "$DEST/.env"
  PW="$(openssl rand -base64 32 | tr -d '\n=/' | head -c 40)"
  sed -i "s|CHANGE_ME_LONG_RANDOM|$PW|" "$DEST/.env"
  echo "Wrote $DEST/.env (new Postgres password)."
else
  echo "Keeping existing $DEST/.env"
fi

# Detect Tailscale IP and patch bind if present
TS_IP="$(ip -4 addr show tailscale0 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1 || true)"
if [[ -n "${TS_IP:-}" ]]; then
  sed -i "s|^FORGEJO_BIND_IP=.*|FORGEJO_BIND_IP=$TS_IP|" "$DEST/.env"
  sed -i "s|^FORGEJO_ROOT_URL=.*|FORGEJO_ROOT_URL=http://$TS_IP:3000/|" "$DEST/.env"
  echo "Bound to Tailscale IP $TS_IP"
fi

cd "$DEST"
docker compose pull
docker compose up -d

if [[ -f "$SRC/lanicenter-forgejo.service" ]]; then
  cp "$SRC/lanicenter-forgejo.service" /etc/systemd/system/lanicenter-forgejo.service
  systemctl daemon-reload
  systemctl enable lanicenter-forgejo.service
fi

if [[ -f "$SRC/lanicenter-forgejo-backup.timer" ]]; then
  cp "$SRC/backup.sh" /usr/local/sbin/lanicenter-forgejo-backup
  chmod +x /usr/local/sbin/lanicenter-forgejo-backup
  cp "$SRC/lanicenter-forgejo-backup.service" /etc/systemd/system/
  cp "$SRC/lanicenter-forgejo-backup.timer" /etc/systemd/system/
  systemctl daemon-reload
  systemctl enable --now lanicenter-forgejo-backup.timer
fi

echo ""
echo "Forgejo starting. First-run: open ROOT_URL from Tailscale Mac only."
echo "  grep FORGEJO_ROOT_URL $DEST/.env"
echo "Privacy check:"
echo "  ss -lntp | grep -E ':3000|:2222'   # expect $TS_IP / 127.0.0.1 only"
docker compose -f "$DEST/docker-compose.yml" --env-file "$DEST/.env" ps
