#!/usr/bin/env bash
# Paste into Linux RDP terminal as adminuser — restores public api.lanicenter.com
set -euo pipefail

PUBKEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair'

echo "== Cloudflare tunnel repair =="

echo "-- units --"
systemctl list-units --type=service --all 'cloudflared*' 'lani*tunnel*' 'sana*tunnel*' --no-pager 2>/dev/null || true  # sana* = pre-Lani

restart_unit() {
  local u="$1"
  if systemctl list-unit-files "$u" 2>/dev/null | grep -q "$u"; then
    echo "restarting $u …"
    sudo systemctl enable "$u" 2>/dev/null || true
    sudo systemctl restart "$u"
    sleep 2
    systemctl is-active "$u" || true
    return 0
  fi
  return 1
}

restart_unit cloudflared.service \
  || restart_unit lani-center-tunnel.service \
  || restart_unit sana-center-tunnel.service \
  || true

# If no systemd unit, try config / token file run
if ! systemctl is-active cloudflared >/dev/null 2>&1 \
   && ! systemctl is-active lani-center-tunnel >/dev/null 2>&1; then
  echo "No active tunnel unit — looking for token/config…"
  TOKEN_FILE=""
  for f in \
    "$HOME/.cloudflared/token" \
    "$HOME/.cloudflared/tunnel-token" \
    /etc/cloudflared/token \
    /etc/cloudflared/tunnel-token \
    /run/cloudflared/token; do
    if [ -f "$f" ]; then TOKEN_FILE="$f"; break; fi
  done
  CFG="$HOME/.cloudflared/config.yml"
  if [ -n "$TOKEN_FILE" ]; then
    echo "Starting cloudflared with token-file $TOKEN_FILE"
    sudo pkill -f 'cloudflared tunnel' 2>/dev/null || true
    nohup sudo cloudflared tunnel run --token-file "$TOKEN_FILE" >/tmp/cloudflared-manual.log 2>&1 &
    sleep 3
  elif [ -f "$CFG" ]; then
    echo "Starting cloudflared with $CFG"
    sudo pkill -f 'cloudflared tunnel' 2>/dev/null || true
    nohup cloudflared tunnel --config "$CFG" run >/tmp/cloudflared-manual.log 2>&1 &
    sleep 3
  else
    echo "ERROR: no cloudflared unit/token/config found"
    ls -la "$HOME/.cloudflared" 2>/dev/null || true
    ls -la /etc/cloudflared 2>/dev/null || true
    systemctl cat cloudflared.service 2>/dev/null | head -40 || true
  fi
fi

echo "-- recent logs --"
sudo journalctl -u cloudflared -n 40 --no-pager 2>/dev/null || true
sudo journalctl -u lani-center-tunnel -n 20 --no-pager 2>/dev/null || true
tail -n 40 /tmp/cloudflared-manual.log 2>/dev/null || true

echo "-- local API --"
curl -sS -m 4 -H 'Accept: application/json' http://127.0.0.1:3010/api/health || echo 'LOCAL_API_DOWN'

echo "-- public API via Cloudflare (may take a few seconds) --"
ok=0
for i in 1 2 3 4 5 6 7 8; do
  if curl -fsS -m 8 -H 'Accept: application/json' https://api.lanicenter.com/api/health | grep -q online; then
    echo "PUBLIC_OK"
    curl -sS -m 8 -H 'Accept: application/json' https://api.lanicenter.com/api/health
    echo
    ok=1
    break
  fi
  echo "attempt $i …"
  sleep 3
done
[ "$ok" = 1 ] || echo "PUBLIC_STILL_DOWN — check Zero Trust tunnel connectors in Cloudflare dashboard"

echo "-- install Windows SSH key for follow-up --"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys" && chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" || echo "$PUBKEY" >> "$HOME/.ssh/authorized_keys"
echo "DONE"
