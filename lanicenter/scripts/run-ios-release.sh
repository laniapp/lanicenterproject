#!/usr/bin/env bash
# Fast buyer run for iOS.
# - Simulator: --profile (AOT; Flutter rejects --release on Simulator)
# - Physical iPhone: --release (true ship binary)
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-}"
MODE="${2:-}"

BOOT_UDID="$(xcrun simctl list devices booted 2>/dev/null | awk -F'[()]' '/Booted/{print $2; exit}' || true)"

if [[ -z "$DEVICE" ]]; then
  if [[ -n "$BOOT_UDID" ]]; then
    DEVICE="$BOOT_UDID"
  else
    DEVICE="$(flutter devices 2>/dev/null | awk '/•/{print $NF}' | head -1 || true)"
  fi
fi

if [[ -z "$DEVICE" ]]; then
  echo "No iOS device/simulator found. Boot Simulator or plug in an iPhone."
  exit 1
fi

is_sim=0
if [[ -n "$BOOT_UDID" && "$DEVICE" == "$BOOT_UDID" ]]; then
  is_sim=1
fi
# Flutter device ids for sims are UDIDs; physical often look different
if flutter devices 2>/dev/null | grep -F "$DEVICE" | grep -qi simulator; then
  is_sim=1
fi

if [[ -z "$MODE" ]]; then
  if [[ "$is_sim" -eq 1 ]]; then
    MODE=profile
  else
    MODE=release
  fi
fi

echo "→ flutter run --$MODE -d $DEVICE"
exec flutter run "--$MODE" -d "$DEVICE"
