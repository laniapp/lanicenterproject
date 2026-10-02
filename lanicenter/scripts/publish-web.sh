#!/usr/bin/env bash
# Publish Flutter web build to lanicenter.com (customer website).
# Keeps APK releases under public/site/releases untouched.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$ROOT/../server/deploy/scripts" && pwd)/load-paths.sh"
SERVER_ROOT="${LANICENTER_SERVER_ROOT}"
SRC="${1:-$ROOT/build/web}"
DEST="$SERVER_ROOT/public/app-web"
STAMP="$(date -u +%Y%m%d%H%M%S)"

if [[ ! -f "$SRC/index.html" ]]; then
  echo "Missing Flutter web build: $SRC/index.html"
  echo "Run: flutter build web --release --base-href /"
  exit 1
fi

mkdir -p "$DEST"
# Replace published web assets atomically-ish; never touch site/releases.
rsync -a --delete \
  --exclude '.git' \
  "$SRC/" "$DEST/"

# Keep a small publish marker for ops / cache busting.
cat > "$DEST/.publish.json" <<EOF
{
  "publishedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "source": "lanicenter/build/web",
  "stamp": "${STAMP}"
}
EOF
chmod -R a+rX "$DEST"
chmod 644 "$DEST/.publish.json" "$DEST/index.html"

echo "Published Flutter customer web → $DEST"
echo "Served on lanicenter.com (and lanicenter.com → app redirect)"
