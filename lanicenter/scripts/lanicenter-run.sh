#!/usr/bin/env bash
# Huawei wireless: logcat scraping inside `flutter run` fails, so hotkeys never arm.
# Flow: install APK → start app → read VM URL via adb exec-out → flutter attach (stock keys).
set -euo pipefail

# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$(dirname "$0")/../../server/deploy/scripts" && pwd)/load-paths.sh"
ROOT="${LANICENTER_BUYER_APP}"
FLUTTER_BIN=/home/adminuser/Documents/programs/flutter/bin
APP_ID=com.lanicenter.app
ACTIVITY=com.lanicenter.app/.MainActivity
# Persistent wireless ADB (adb tcpip 5555) — no daily re-pair.
# After phone reboot only: pair/connect once, then: adb tcpip 5555
DEFAULT_DEV=100.104.178.123:5555

export PATH="$FLUTTER_BIN:/home/adminuser/Android/Sdk/platform-tools:/usr/bin:/bin:$PATH"
export HOME=/home/adminuser
export PUB_CACHE=/home/adminuser/.pub-cache
export ANDROID_HOME=/home/adminuser/Android/Sdk
export ANDROID_SDK_ROOT=/home/adminuser/Android/Sdk

if [[ "$(id -u)" -eq 0 ]]; then
  exec sudo -u adminuser -H -- "$0" "$@"
fi

tmux kill-session -t lanicenter 2>/dev/null || true

if [[ -e "$ROOT/windows/flutter/ephemeral/.plugin_symlinks" ]] && \
   [[ "$(stat -c %U "$ROOT/windows/flutter/ephemeral/.plugin_symlinks" 2>/dev/null || true)" == "root" ]]; then
  sudo rm -rf "$ROOT/windows/flutter/ephemeral/.plugin_symlinks" \
               "$ROOT/linux/flutter/ephemeral/.plugin_symlinks" 2>/dev/null || true
  sudo chown -R adminuser:adminuser "$ROOT" 2>/dev/null || true
fi

DEV="${1:-}"
if [[ -z "$DEV" ]]; then
  DEV="$(adb devices 2>/dev/null | awk '/\tdevice$/{print $1; exit}')"
fi
# Prefer stable tcpip :5555 — auto-reconnect, no pairing code.
if [[ -z "$DEV" ]] || ! adb devices 2>/dev/null | grep -q "^${DEV}[[:space:]]\+device"; then
  DEV="$DEFAULT_DEV"
fi
if ! adb devices 2>/dev/null | grep -q "^${DEV}[[:space:]]\+device"; then
  echo "Reconnecting $DEV …"
  adb connect "$DEV" || true
  sleep 1
fi
if ! adb devices 2>/dev/null | grep -q "^${DEV}[[:space:]]\+device"; then
  echo "No device at $DEFAULT_DEV."
  echo "Phone rebooted or ADB reset? One-time fix:"
  echo "  1) Wireless pair+connect (or USB)"
  echo "  2) adb -s <device> tcpip 5555"
  echo "  3) adb connect 100.104.178.123:5555"
  exit 1
fi

cd "$ROOT"
echo "Device: $DEV"

echo "Building & installing (debug)…"
flutter install -d "$DEV" --debug --device-timeout 120


echo "Starting app…"
adb -s "$DEV" shell am force-stop "$APP_ID" >/dev/null 2>&1 || true
adb -s "$DEV" logcat -c >/dev/null 2>&1 || true
adb -s "$DEV" shell am start -n "$ACTIVITY" >/dev/null

echo "Waiting for Dart VM service URL…"
URL=""
for _ in $(seq 1 45); do
  URL="$(adb -s "$DEV" exec-out logcat -d 2>/dev/null \
    | grep -oE 'http://127\.0\.0\.1:[0-9]+/[A-Za-z0-9_=+/-]+' \
    | tail -1 || true)"
  if [[ -n "$URL" ]]; then
    break
  fi
  sleep 1
done

if [[ -z "$URL" ]]; then
  echo "Could not find Dart VM URL in device logs."
  echo "Is the app open on the phone? Try again."
  exit 1
fi

PORT="$(echo "$URL" | sed -n 's|.*127.0.0.1:\([0-9]*\)/.*|\1|p')"
echo "VM: $URL"
adb -s "$DEV" forward --remove-all >/dev/null 2>&1 || true
adb -s "$DEV" forward "tcp:${PORT}" "tcp:${PORT}" >/dev/null

echo ""
echo "Attaching (Flutter's own console) — wait for: Flutter run key commands"
echo "Then: r=reload  R=restart  q=quit"
echo ""

# Real PTY for Cursor SSH so r/R/q are handled by flutter attach
exec script -qefc "flutter attach -d $(printf '%q' "$DEV") --debug-url=$(printf '%q' "$URL") --no-dds" /dev/null
