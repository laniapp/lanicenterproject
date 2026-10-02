#!/usr/bin/env bash
# Print buyer "fully perfect" gate status — automated vs device-only.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VER="$(grep '^version:' pubspec.yaml | awk '{print $2}')"
echo "=== Lani buyer QA status ($VER) ==="
echo

pass=0
fail=0
gate() {
  local name="$1" cmd="$2"
  printf '%-28s' "$name"
  if eval "$cmd" >/dev/null 2>&1; then
    echo "✓"
    pass=$((pass + 1))
  else
    echo "✗"
    fail=$((fail + 1))
  fi
}

gate "flutter analyze" "flutter analyze"
gate "flutter test (24+)" "flutter test"
gate "API smoke (9 checks)" "./scripts/buyer-api-smoke.sh"
gate "Checkout COD+QI+ZAIN" "./scripts/buyer-checkout-smoke.sh http://127.0.0.1:3010"
gate "APK published" "test -f ../server/public/site/releases/lanicenter.apk"
gate "ADB device online" "adb devices | awk '/\tdevice$/{exit 0} END{exit 1}'"

echo
echo "Automated: $pass passed, $fail failed"
echo
echo "Device-only (manual checklist):"
echo "  - Guest/auth, checkout COD+Qi+Zain, deep links, offline toast, RTL ckb/ar"
echo "  - Run: docs/qa-buyer-checklist.md after scripts/adb-phone.sh connect"
echo "  - Or: ./scripts/buyer-device-smoke.sh (install + /orders deep link)"
if ! adb devices | awk '/\tdevice$/{found=1} END{exit !found}'; then
  echo
  echo "No device online. Phone unreachable or emulator needs KVM (/dev/kvm)."
fi
