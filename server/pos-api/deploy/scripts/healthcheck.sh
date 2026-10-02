#!/usr/bin/env sh
# Verify tunnel + API health from the public URL.
# Usage: PUBLIC_API_URL=https://api.yourdomain.com ./healthcheck.sh

set -eu
URL="${PUBLIC_API_URL:-}"
if [ -z "$URL" ]; then
  echo "Set PUBLIC_API_URL first"
  exit 1
fi

URL="${URL%/}/health"
echo "Checking $URL ..."
BODY=$(wget -qO- "$URL" || curl -fsS "$URL")
echo "$BODY"
echo "$BODY" | grep -q '"status":"ok"' || echo "$BODY" | grep -q '"tunnelReady":true'
echo "OK"
