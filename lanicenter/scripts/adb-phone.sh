#!/usr/bin/env bash
# Wireless ADB for the buyer device (Honor / Huawei on Tailscale).
# Usage: scripts/adb-phone.sh          # connect (auto-discover Tailscale Android)
#        scripts/adb-phone.sh status
#        scripts/adb-phone.sh arm      # after pair/USB: enable tcpip 5555
#        LANI_PHONE_IP=x.x.x.x scripts/adb-phone.sh connect
set -euo pipefail

export PATH="/usr/local/bin:/home/adminuser/Android/Sdk/platform-tools:$PATH"

# Prefer explicit IP; else Tailscale Android peer; else last-known defaults.
discover_phone_ip() {
  if [[ -n "${LANI_PHONE_IP:-}" ]]; then
    echo "$LANI_PHONE_IP"
    return
  fi
  if command -v tailscale >/dev/null 2>&1; then
    local tip
    tip="$(tailscale status 2>/dev/null | awk '/android/{print $1; exit}')"
    if [[ -n "$tip" ]]; then
      echo "$tip"
      return
    fi
  fi
  # Historical defaults (may be stale if Tailscale IP rotated).
  echo "100.104.178.123"
}

PHONE_IP="$(discover_phone_ip)"
STABLE="${PHONE_IP}:5555"
# Also try the other known Honor Tailscale IP if primary fails.
ALT_IPS=("100.89.210.82" "100.104.178.123")

cmd="${1:-connect}"

try_connect() {
  local target="$1"
  echo "adb connect $target …"
  timeout 8 adb connect "$target" 2>&1 || true
}

case "$cmd" in
  status)
    echo "Preferred: $STABLE (LANI_PHONE_IP=${LANI_PHONE_IP:-auto})"
    if command -v tailscale >/dev/null 2>&1; then
      echo "--- tailscale android ---"
      tailscale status 2>/dev/null | awk '/android/ || NR==1' || true
    fi
    adb devices -l
    ;;
  arm)
    DEV="$(adb devices | awk '/\tdevice$/{print $1; exit}')"
    if [[ -z "$DEV" ]]; then
      echo "No device online. Pair/connect once first, then: $0 arm"
      exit 1
    fi
    echo "Arming tcpip 5555 on $DEV …"
    adb -s "$DEV" tcpip 5555
    sleep 2
    try_connect "$STABLE"
    adb devices -l
    echo "Done. Daily use: adb connect $STABLE   (or just: $0)"
    ;;
  connect|*)
    # Drop stale offline TCP endpoints
    while IFS= read -r serial; do
      [[ -n "$serial" ]] && adb disconnect "$serial" >/dev/null 2>&1 || true
    done < <(adb devices | awk '/\toffline$/{print $1}')

    try_connect "$STABLE"
    if ! adb devices | awk '/\tdevice$/{found=1} END{exit !found}'; then
      for ip in "${ALT_IPS[@]}"; do
        [[ "$ip" == "$PHONE_IP" ]] && continue
        try_connect "${ip}:5555"
        adb devices | awk '/\tdevice$/{found=1} END{exit !found}' && break
      done
    fi
    adb devices -l
    if ! adb devices | awk '/\tdevice$/{found=1} END{exit !found}'; then
      echo
      echo "No online device."
      echo "  1) Power on Honor Magic8 Pro and join Tailscale"
      echo "  2) Enable wireless debugging / keep tcpip 5555 armed"
      echo "  3) Re-run: $0 connect"
      echo "  Or USB once, then: $0 arm"
      exit 1
    fi
    ;;
esac
