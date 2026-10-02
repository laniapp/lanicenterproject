#!/usr/bin/env bash
# One-shot heal for root-owned Flutter junk. Run: sudo bash scripts/heal-flutter-perms.sh
set -euo pipefail
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$(dirname "$0")/../../server/deploy/scripts" && pwd)/load-paths.sh"
ROOT="${LANICENTER_BUYER_APP}"
FLUTTER_BIN=/home/adminuser/Documents/programs/flutter/bin
PUB_CACHE_DIR=/home/adminuser/.pub-cache

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Use: sudo bash $0" >&2
  exit 1
fi

rm -rf \
  "$ROOT/windows/flutter/ephemeral/.plugin_symlinks" \
  "$ROOT/linux/flutter/ephemeral/.plugin_symlinks"
rm -f "$ROOT/.flutter-plugins-dependencies"
mkdir -p "$ROOT/windows/flutter/ephemeral" "$ROOT/linux/flutter/ephemeral"
chown -R adminuser:adminuser "$ROOT"
chmod +x "$ROOT/android/gradlew" 2>/dev/null || true
chown -R adminuser:adminuser "$FLUTTER_BIN/cache" "$PUB_CACHE_DIR" 2>/dev/null || true

# Install run helper (always drops to adminuser for flutter)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [[ -f "$SCRIPT_DIR/lanicenter-run.sh" ]]; then
  cp "$SCRIPT_DIR/lanicenter-run.sh" /usr/local/bin/run
  chmod +x /usr/local/bin/run
fi

# Refresh deps as adminuser
sudo -u adminuser -H env -i \
  HOME=/home/adminuser USER=adminuser \
  PUB_CACHE="$PUB_CACHE_DIR" \
  PATH="$FLUTTER_BIN:/usr/bin:/bin" \
  bash --noprofile --norc -c "cd $(printf '%q' "$ROOT") && flutter pub get"

# Wipe again — pub get may recreate platform symlinks
rm -rf \
  "$ROOT/windows/flutter/ephemeral/.plugin_symlinks" \
  "$ROOT/linux/flutter/ephemeral/.plugin_symlinks"
chown -R adminuser:adminuser "$ROOT"

echo "OK — project owned by adminuser. Exit root (exit), then: run"
