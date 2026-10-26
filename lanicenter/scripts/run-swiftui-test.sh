#!/usr/bin/env bash
# Launch the pure SwiftUI Liquid Glass storefront TEST on the booted Simulator.
# This is NOT the production Flutter app — it is a native UI spike.
set -euo pipefail
cd "$(dirname "$0")/.."

BOOT="$(xcrun simctl list devices booted 2>/dev/null | awk -F'[()]' '/Booted/{print $2; exit}' || true)"
if [[ -z "$BOOT" ]]; then
  echo "Boot an iPhone Simulator first."
  exit 1
fi

echo "→ Pure SwiftUI Liquid Glass test on $BOOT"
exec flutter run -d "$BOOT" -- --lani-swiftui-test
