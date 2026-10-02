#!/usr/bin/env bash
# Stream phone Flutter errors into debug/phone_errors.txt (open in Cursor).
#
# Usage (USB phone connected, app installed / flutter run active):
#   ./scripts/watch_phone_logs.sh
#
# Then open: debug/phone_errors.txt

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/debug"
OUT="$OUT_DIR/phone_errors.txt"
mkdir -p "$OUT_DIR"

echo "=== Lani Supplier phone log watcher ===" | tee "$OUT"
echo "Started: $(date -Iseconds)" | tee -a "$OUT"
echo "Writing errors to: $OUT" | tee -a "$OUT"
echo "Filter: Flutter + LANI_ERR / exceptions" | tee -a "$OUT"
echo "----------------------------------------" | tee -a "$OUT"

if ! command -v adb >/dev/null 2>&1; then
  echo "adb not found. Install Android platform-tools." | tee -a "$OUT"
  exit 1
fi

DEVICES="$(adb devices | awk 'NR>1 && $2=="device" {print $1}')"
if [ -z "$DEVICES" ]; then
  echo "No phone connected via USB (adb devices empty)." | tee -a "$OUT"
  echo "Plug in the phone, enable USB debugging, then re-run." | tee -a "$OUT"
  exit 1
fi

echo "Device(s): $DEVICES" | tee -a "$OUT"

# Clear old buffer noise, then follow.
adb logcat -c >/dev/null 2>&1 || true

# Match Flutter prints, Dart exceptions, and our [LANI_ERR] tag.
adb logcat -v time \
  '*:S' \
  'flutter:V' \
  'FlutterJNI:V' \
  'AndroidRuntime:E' \
  'System.err:W' \
  2>&1 | while IFS= read -r line; do
  # Keep errors / our tags / stack-ish lines; drop pure chatter.
  if echo "$line" | grep -Eqi 'LANI_ERR|EXCEPTION|Error|Exception|FAILED|FATAL|StackTrace|Another exception|═══|SSE status 404|connect failed'; then
    echo "$line" | tee -a "$OUT"
  fi
done
