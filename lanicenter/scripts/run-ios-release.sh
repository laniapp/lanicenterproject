#!/usr/bin/env bash
# Fastest buyer iOS experience.
#
# IMPORTANT: Flutter does NOT support --release or --profile on the iOS
# Simulator (tooling limitation). True ship speed needs a physical iPhone:
#
#   ./scripts/run-ios-release.sh
#
# Simulator stays on optimized debug (still includes our release image-cache
# and network fixes when kReleaseMode is false). For AOT on Mac desktop:
#   flutter build macos --release && open build/macos/Build/Products/Release/lanicenter.app
#   (flutter config --enable-macos-arm64-only if Xcode dual-arch crashes)
set -euo pipefail
cd "$(dirname "$0")/.."

echo "Checking for a physical iPhone…"
# Give wireless devices a moment to appear
DEVICES_JSON="$(flutter devices --machine 2>/dev/null || echo '[]')"
PHYS="$(python3 - <<'PY' "$DEVICES_JSON"
import json,sys
raw=sys.argv[1] if len(sys.argv)>1 else '[]'
try: data=json.loads(raw)
except Exception: data=[]
for d in data:
  if d.get('targetPlatform')!='ios': continue
  if d.get('emulator') is True: continue
  # simulator ids are UUIDs; physical have different id shapes / emulator false
  if d.get('emulator') is False or d.get('isEmulator') is False:
    print(d.get('id','')); break
  # Some tool versions only set platform
  cat=(d.get('category') or '')
  name=(d.get('name') or '')
  if 'simulator' not in name.lower() and d.get('id'):
    # skip if id looks like simctl UUID already listed as emulator
    pass
print('')
PY
)" || true

# Fallback parse of flutter devices text
if [[ -z "${PHYS// }" ]]; then
  PHYS="$(flutter devices 2>/dev/null | awk -F'•' '
    /ios/ && $0 !~ /simulator/ && $0 !~ /Simulator/ {
      gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2; exit
    }')"
fi

if [[ -n "${PHYS// }" ]]; then
  echo "→ Physical device $PHYS — flutter run --release"
  exec flutter run --release -d "$PHYS"
fi

echo
echo "No physical iPhone connected."
echo "Flutter cannot run --release / --profile on the iOS Simulator."
echo
echo "Options:"
echo "  1) Plug in an iPhone (Developer Mode + trust) then re-run this script"
echo "  2) Feel AOT speed on Mac:  flutter run --release -d macos"
echo "  3) Keep Simulator:         flutter run -d <sim-udid>   (debug only)"
echo
BOOT="$(xcrun simctl list devices booted 2>/dev/null | awk -F'[()]' '/Booted/{print $2; exit}' || true)"
if [[ -n "$BOOT" ]]; then
  echo "Booted Simulator $BOOT — starting optimized debug…"
  exec flutter run -d "$BOOT"
fi
exit 1
