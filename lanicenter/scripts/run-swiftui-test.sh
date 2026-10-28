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

BUNDLE_ID="com.lanicenter.app"
echo "→ Enabling SwiftUI test flag on Simulator $BOOT"
echo "   (clear with: xcrun simctl spawn $BOOT defaults delete $BUNDLE_ID lani.swiftui.test)"
xcrun simctl spawn "$BOOT" defaults write "$BUNDLE_ID" lani.swiftui.test -bool true

echo "→ Building & running (SceneDelegate swaps to pure SwiftUI)"
echo "   For production Flutter glass: delete the flag, then flutter run"
exec flutter run -d "$BOOT"
