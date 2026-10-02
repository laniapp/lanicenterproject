#!/usr/bin/env bash
# Device smoke for buyer QA matrix — run after `scripts/adb-phone.sh connect`.
# Installs latest published APK, launches app, probes deep-link intents.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$ROOT/../server/deploy/scripts" && pwd)/load-paths.sh"
APK="${LANICENTER_SERVER_ROOT}/public/site/releases/lanicenter.apk"
APP_ID=com.lanicenter.app
ACTIVITY="${APP_ID}/.MainActivity"
DEEP_LINK="lanicenter://app/orders"
HTTPS_DEEP_LINK="https://lanicenter.com/orders"

BOOT_TIMEOUT_SEC="${LANI_ADB_BOOT_TIMEOUT:-300}"

export PATH="/home/adminuser/Android/Sdk/platform-tools:$PATH"

# Drop stale offline TCP endpoints so we don't pick a dead serial.
while IFS= read -r serial; do
  [[ -n "$serial" ]] && adb disconnect "$serial" >/dev/null 2>&1 || true
done < <(adb devices | awk '/\toffline$/{print $1}')

wait_for_device() {
  local dev="$1"
  local deadline=$((SECONDS + BOOT_TIMEOUT_SEC))
  echo "Waiting for $dev (boot + package manager, up to ${BOOT_TIMEOUT_SEC}s) …"
  while (( SECONDS < deadline )); do
    local state
    state="$(adb devices | awk -v d="$dev" '$1==d {print $2}')"
    if [[ "$state" != "device" ]]; then
      sleep 5
      continue
    fi
    local boot pkg
    boot="$(adb -s "$dev" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
    pkg="$(adb -s "$dev" shell pm path android 2>/dev/null | head -1 || true)"
    if [[ "$boot" == "1" && -n "$pkg" ]]; then
      echo "✓ $dev ready (boot_completed=1)"
      return 0
    fi
    sleep 10
  done
  echo "✗ $dev not ready after ${BOOT_TIMEOUT_SEC}s"
  return 1
}

pick_device() {
  if [[ -n "${ADB_SERIAL:-}" ]]; then
    echo "$ADB_SERIAL"
    return
  fi
  # Prefer stable emulator serial over random forwarded TCP ports.
  local emu
  emu="$(adb devices | awk '/^emulator-[0-9]+\tdevice$/{print $1; exit}')"
  if [[ -n "$emu" ]]; then
    echo "$emu"
    return
  fi
  adb devices | awk '/\tdevice$/{print $1; exit}'
}

DEV="$(pick_device)"
if [[ -z "$DEV" ]]; then
  echo "No online device. Run: scripts/adb-phone.sh connect"
  exit 1
fi

wait_for_device "$DEV"

if [[ ! -f "$APK" ]]; then
  echo "Missing APK: $APK"
  exit 1
fi

echo "Device: $DEV"
echo "Installing $APK …"
adb -s "$DEV" install -r "$APK"

echo "Cold start …"
adb -s "$DEV" shell am force-stop "$APP_ID" || true
adb -s "$DEV" shell am start -n "$ACTIVITY" -a android.intent.action.MAIN -c android.intent.category.LAUNCHER

sleep 3
echo "Deep link → orders via custom scheme (guest should prompt sign-in) …"
adb -s "$DEV" shell am start -a android.intent.action.VIEW -d "$DEEP_LINK" "$APP_ID" 2>/dev/null || \
  adb -s "$DEV" shell am start -a android.intent.action.VIEW -d "$DEEP_LINK" || \
  adb -s "$DEV" shell am start -a android.intent.action.VIEW -d "$HTTPS_DEEP_LINK" "$APP_ID" || true

sleep 2
echo "Checking process …"
if adb -s "$DEV" shell pidof "$APP_ID" >/dev/null 2>&1; then
  echo "✓ App running after deep link"
else
  echo "✗ App not running — check logcat"
  adb -s "$DEV" logcat -d -t 40 | tail -20
  exit 1
fi

echo "Done. Complete manual rows in docs/qa-buyer-checklist.md on device."
