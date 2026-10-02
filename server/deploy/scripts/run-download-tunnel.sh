#!/usr/bin/env bash
# Locally-managed tunnel for download.lanicenter.com + m.lanicenter.com.
# Production main tunnel (token) lacks these Public Hostnames; this replica owns DNS.
set -euo pipefail

NAME=lanicenter-download
CFG="${HOME}/.cloudflared/config-download.yml"
LOG=/tmp/cloudflared-download.log

TID=$(cloudflared tunnel list 2>/dev/null | awk -v n="$NAME" '$2==n {print $1; exit}')
if [[ -z "${TID}" ]]; then
  echo "Tunnel $NAME missing — create it first: cloudflared tunnel create $NAME" >&2
  exit 1
fi

CRED="${HOME}/.cloudflared/${TID}.json"
if [[ ! -r "$CRED" ]]; then
  echo "Missing credentials: $CRED" >&2
  exit 1
fi

cat > "$CFG" <<EOF
tunnel: ${TID}
credentials-file: ${CRED}
ingress:
  - hostname: download.lanicenter.com
    service: http://127.0.0.1:3010
  - hostname: m.lanicenter.com
    service: http://127.0.0.1:3010
  - service: http_status:404
EOF

cloudflared tunnel --config "$CFG" ingress validate

# Ensure DNS points at this tunnel
cloudflared tunnel route dns -f "$NAME" download.lanicenter.com >/dev/null || true
cloudflared tunnel route dns -f "$NAME" m.lanicenter.com >/dev/null || true

pkill -f 'config-download.yml' 2>/dev/null || true
sleep 1
nohup cloudflared --no-autoupdate tunnel --config "$CFG" run >>"$LOG" 2>&1 &
echo "started pid=$! log=$LOG"
sleep 3
tail -n 25 "$LOG" || true
curl -sSI https://download.lanicenter.com/ | head -n 12 || true
curl -sSI https://m.lanicenter.com/ | head -n 12 || true
