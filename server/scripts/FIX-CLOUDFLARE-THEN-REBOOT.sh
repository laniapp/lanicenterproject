#!/usr/bin/env bash
# Paste into Linux RDP terminal as adminuser.
# Restarts Cloudflare tunnel (+ API), installs Windows SSH key, then REBOOTS.
set -euo pipefail

PUBKEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair'

echo "== 1) Restart API + Cloudflare tunnel =="
sudo systemctl restart lanicenter-api.service 2>/dev/null || true

restart_unit() {
  local u="$1"
  if systemctl list-unit-files "$u" 2>/dev/null | grep -q "$u"; then
    echo "restart $u"
    sudo systemctl enable "$u" 2>/dev/null || true
    sudo systemctl restart "$u" || true
    systemctl is-active "$u" || true
    return 0
  fi
  return 1
}

restart_unit cloudflared.service \
  || restart_unit lani-center-tunnel.service \
  || restart_unit sana-center-tunnel.service \
  || true

# Fallback: token / config run
if ! systemctl is-active --quiet cloudflared 2>/dev/null \
   && ! systemctl is-active --quiet lani-center-tunnel 2>/dev/null; then
  TOKEN_FILE=""
  for f in "$HOME/.cloudflared/token" "$HOME/.cloudflared/tunnel-token" \
           /etc/cloudflared/token /etc/cloudflared/tunnel-token; do
    [ -f "$f" ] && TOKEN_FILE="$f" && break
  done
  if [ -n "$TOKEN_FILE" ]; then
    sudo pkill -f 'cloudflared tunnel' 2>/dev/null || true
    sudo systemctl stop cloudflared 2>/dev/null || true
    nohup sudo cloudflared tunnel run --token-file "$TOKEN_FILE" >/tmp/cloudflared-manual.log 2>&1 &
  elif [ -f "$HOME/.cloudflared/config.yml" ]; then
    sudo pkill -f 'cloudflared tunnel' 2>/dev/null || true
    nohup cloudflared tunnel --config "$HOME/.cloudflared/config.yml" run >/tmp/cloudflared-manual.log 2>&1 &
  fi
  sleep 3
fi

echo "== 2) Install Windows SSH key =="
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys" && chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" || echo "$PUBKEY" >> "$HOME/.ssh/authorized_keys"

echo "== 3) Health checks =="
echo -n "local:  "; curl -sS -m 4 -H 'Accept: application/json' http://127.0.0.1:3010/api/health || echo DOWN
echo
PUBLIC_OK=0
for i in 1 2 3 4 5 6; do
  if curl -fsS -m 8 -H 'Accept: application/json' https://api.lanicenter.com/api/health 2>/dev/null | grep -q online; then
    echo "public: OK"
    PUBLIC_OK=1
    break
  fi
  echo "public attempt $i …"
  sleep 2
done
[ "$PUBLIC_OK" = 1 ] || echo "public: STILL DOWN (reboot may recover cloudflared)"

echo "== 4) Tunnel logs (tail) =="
sudo journalctl -u cloudflared -n 25 --no-pager 2>/dev/null || true

echo "== 5) REBOOT in 5s =="
sleep 5
sudo systemctl reboot || sudo reboot
