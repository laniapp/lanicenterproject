#!/usr/bin/env bash
# Run buyer as a true RELEASE build on the booted iOS Simulator / device.
# Debug `flutter run` is JIT + asserts — feels heavy. Use this for "real" speed.
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-}"
if [[ -z "$DEVICE" ]]; then
  DEVICE="$(flutter devices 2>/dev/null | awk '/iPhone|iPad|ios/{print $NF; exit}' || true)"
  # Prefer booted simulator id when present
  BOOT="$(xcrun simctl list devices booted 2>/dev/null | awk -F'[()]' '/Booted/{print $2; exit}' || true)"
  if [[ -n "$BOOT" ]]; then
    DEVICE="$BOOT"
  fi
fi

if [[ -z "$DEVICE" ]]; then
  echo "No iOS device/simulator found. Boot Simulator first."
  exit 1
fi

echo "→ flutter run --release -d $DEVICE"
exec flutter run --release -d "$DEVICE" --no-pub
