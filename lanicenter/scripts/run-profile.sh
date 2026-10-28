#!/usr/bin/env bash
# Phone-free Flutter --profile for buyer (AOT + no debug asserts).
# iOS Simulator cannot run profile/release (Flutter AOT is device-only).
# Default: macOS desktop. Optional: pass a physical device id.
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-macos}"

if [[ "$DEVICE" == "macos" || "$DEVICE" == "mac" ]]; then
  exec flutter run -d macos --profile
fi

# Physical iPhone only — simulators reject --profile upstream.
MODE=$(flutter devices --machine 2>/dev/null | python3 -c "
import json,sys
want=sys.argv[1]
for d in json.load(sys.stdin):
  if d.get('id')==want or want in (d.get('name') or ''):
    print('sim' if d.get('emulator') else 'device')
    break
else:
  print('unknown')
" "$DEVICE" 2>/dev/null || echo unknown)

if [[ "$MODE" == "sim" ]]; then
  echo "error: iOS Simulator cannot run --profile (Flutter limitation)." >&2
  echo "Use: $0 macos" >&2
  echo "Or:  flutter run -d <simulator-id>   # debug only" >&2
  exit 1
fi

exec flutter run -d "$DEVICE" --profile
