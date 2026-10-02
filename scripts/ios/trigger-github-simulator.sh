#!/usr/bin/env bash
# Build iOS Simulator zips via GitHub Actions (for Appetize.io free browser emulator).
# Usage: ./scripts/ios/trigger-github-simulator.sh [lanicenter|lanicenter_supplier|lanicenter_admin|all]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/scripts/ios/env.sh" 2>/dev/null || true
export PATH="/home/adminuser/Documents/programs/bin:$HOME/.local/bin:$PATH"

APP_IN="${1:-lanicenter}"
case "$APP_IN" in
  all) APPS=(lanicenter lanicenter_supplier lanicenter_admin) ;;
  buyer) APPS=(lanicenter) ;;
  supplier) APPS=(lanicenter_supplier) ;;
  admin) APPS=(lanicenter_admin) ;;
  lanicenter|lanicenter_supplier|lanicenter_admin) APPS=("$APP_IN") ;;
  *)
    echo "Usage: $0 <lanicenter|lanicenter_supplier|lanicenter_admin|all>" >&2
    exit 1
    ;;
esac

if ! command -v gh >/dev/null; then
  echo "gh not found" >&2
  exit 1
fi
if ! gh auth status >/dev/null 2>&1; then
  echo "Run: gh auth login" >&2
  exit 1
fi

cd "$ROOT"
OUT="$ROOT/build/ios-simulator"
mkdir -p "$OUT"

for APP in "${APPS[@]}"; do
  echo "=== Dispatch simulator build: $APP ==="
  gh workflow run ios-simulator-appetize.yml -f "app=$APP"
done

echo "Waiting for runs..."
sleep 8

for APP in "${APPS[@]}"; do
  echo "=== Watching $APP ==="
  # Match by job name
  RUN_ID=""
  for _ in $(seq 1 30); do
    RUN_ID="$(gh run list --workflow=ios-simulator-appetize.yml --limit 10 \
      --json databaseId,name,displayTitle,status,createdAt \
      --jq ".[] | select(.displayTitle | test(\"${APP}\"; \"i\") or .name | test(\"${APP}\"; \"i\")) | .databaseId" \
      2>/dev/null | head -1 || true)"
    # Fallback: newest run
    if [[ -z "$RUN_ID" ]]; then
      RUN_ID="$(gh run list --workflow=ios-simulator-appetize.yml --limit 1 --json databaseId -q '.[0].databaseId')"
    fi
    [[ -n "$RUN_ID" ]] && break
    sleep 2
  done
  echo "Run: https://github.com/$(gh repo view --json nameWithOwner -q .nameWithOwner)/actions/runs/$RUN_ID"
  gh run watch "$RUN_ID" --exit-status
  gh run download "$RUN_ID" -D "$OUT/$APP" || true
  # Flatten zip to OUT
  find "$OUT/$APP" -name '*-simulator.zip' -exec cp -f {} "$OUT/" \;
done

echo ""
echo "Simulator zips in $OUT"
ls -lah "$OUT"/*.zip 2>/dev/null || ls -lahR "$OUT" | head -40
echo ""
echo "Open https://appetize.io/upload (free) → upload each *-simulator.zip → Run in browser."
echo "Optional: gh secret set APPETIZE_API_TOKEN  # then re-run for auto link"
