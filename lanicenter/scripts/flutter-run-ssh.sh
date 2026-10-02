#!/usr/bin/env bash
# Project helper — prefer calling via /usr/local/bin/run
set -euo pipefail
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$(dirname "$0")/../../server/deploy/scripts" && pwd)/load-paths.sh"
ROOT="${LANICENTER_BUYER_APP}"
cd "$ROOT"
export PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}"

ATTACH=0
DEV=""
for a in "$@"; do
  case "$a" in
    --attach|-a|attach) ATTACH=1 ;;
    *) DEV="$a" ;;
  esac
done

if [[ -z "$DEV" ]]; then
  DEV="$(adb devices 2>/dev/null | awk '/\tdevice$/{print $1; exit}')"
fi
if [[ -z "$DEV" ]]; then
  echo "No device. Try: adb connect HOST:5555"
  exit 1
fi

echo "Device: $DEV"
echo ""

for p in 8181 8888 9100 9101 9999 8080; do
  adb -s "$DEV" reverse "tcp:$p" "tcp:$p" >/dev/null 2>&1 || true
done

if [[ "$ATTACH" -eq 1 ]]; then
  exec flutter attach -d "$DEV"
fi

exec flutter run -d "$DEV" --device-timeout 120
