#!/usr/bin/env bash
set -euo pipefail
LOG=/tmp/lanicenter-flutter.log
DEV="${1:-100.104.178.123:5555}"
APP_ID=com.lanicenter.app
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
touch "$LOG"

if ! pgrep -f "flutter logs -d ${DEV}" >/dev/null 2>&1; then
  ( cd "$ROOT" && nohup flutter logs -d "$DEV" >>"$LOG" 2>&1 & )
  echo "started flutter logs"
fi

APP_PID=$(adb -s "$DEV" shell pidof -s "$APP_ID" 2>/dev/null | tr -d '\r' || true)
if [ -n "${APP_PID:-}" ] && ! pgrep -f "adb -s ${DEV} logcat" >/dev/null 2>&1; then
  nohup adb -s "$DEV" logcat -v time --pid="$APP_PID" >>"$LOG" 2>&1 &
  echo "started logcat pid=$APP_PID"
fi

echo ""
echo "SSH console → tailing $LOG"
echo "Hot reload:  (from project) kill -USR1 \$(pgrep -f 'flutter run' | head -1)  # or press r in flutter run tty"
echo "Ctrl+C stops viewing only."
echo ""
exec tail -n 100 -f "$LOG"
