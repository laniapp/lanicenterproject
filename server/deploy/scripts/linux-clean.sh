#!/usr/bin/env bash
# Clean Linux repo — server-only host. Safe to run after PC builds.
#
# Removes Flutter build trees, sync staging junk, Gradle daemons.
# NEVER deletes /var/lib/lanicenter, server/.env, secrets/, or release binaries.
#
# Usage (on Linux):
#   bash server/deploy/scripts/linux-clean.sh

set -euo pipefail

_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./load-paths.sh
source "$_HERE/load-paths.sh"

ROOT="$LANICENTER_PROJECT_ROOT"
echo "==> Cleaning $ROOT (server host mode)"

prune_dir() {
  local d="$1"
  if [ -d "$d" ]; then
    echo "    rm -rf $d"
    rm -rf "$d"
  fi
}

for app in lanicenter lanicenter_supplier lanicenter_admin; do
  prune_dir "$ROOT/$app/build"
  prune_dir "$ROOT/$app/.dart_tool"
  prune_dir "$ROOT/$app/android/.gradle"
  if [ -f "$ROOT/$app/android/gradlew" ]; then
    (cd "$ROOT/$app/android" && ./gradlew --stop >/dev/null 2>&1) || true
  fi
done

prune_dir "$ROOT/desktop-out"
prune_dir "$ROOT/_sync_push"
prune_dir "$ROOT/_fullsync_pull"
prune_dir "$ROOT/_linux_buyer_sync"
prune_dir "$ROOT/_pc_buyer_pre_sync"
prune_dir "$ROOT/tmp_upload"
prune_dir "$ROOT/lanicenter_supplier/linux/flutter/ephemeral"
prune_dir "$ROOT/lanicenter_supplier/windows/flutter/ephemeral"
prune_dir "$ROOT/lanicenter_admin/linux/flutter/ephemeral"
prune_dir "$ROOT/lanicenter_admin/windows/flutter/ephemeral"
prune_dir "$ROOT/lanicenter/linux/flutter/ephemeral"
prune_dir "$ROOT/lanicenter/windows/flutter/ephemeral"

# Keep server/dist — rebuilt on deploy. Optional prune of stale node cache:
# npm cache verify in server happens during deploy.

echo "==> Disk after clean"
du -sh "$ROOT/server" "$ROOT/lanicenter" "$ROOT/lanicenter_supplier" "$ROOT/lanicenter_admin" 2>/dev/null || true
if [ -d /var/lib/lanicenter ]; then
  du -sh /var/lib/lanicenter/* 2>/dev/null || true
fi
echo "Done."
