#!/usr/bin/env bash
# Copy Flutter release APK to staff.lanicenter.com download path.
# Soft-update by default (forceUpdate:false). Set FORCE_UPDATE=1 to block older installs.
# Publishes as lanicenter-admin-<versionName>.apk + stable lanicenter-admin.apk alias.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$ROOT/../server/deploy/scripts" && pwd)/load-paths.sh"
SERVER_ROOT="${LANICENTER_SERVER_ROOT}"
SRC="${1:-$ROOT/build/app/outputs/flutter-apk/app-release.apk}"
DEST_DIR="$SERVER_ROOT/public/staff/releases"
FULL_VER="$(grep '^version:' "$ROOT/pubspec.yaml" | awk '{print $2}')"
VER_NAME="${FULL_VER%%+*}"
VERSIONED_NAME="lanicenter-admin-${VER_NAME}.apk"
DEST_VERSIONED="$DEST_DIR/$VERSIONED_NAME"
DEST_STABLE="$DEST_DIR/lanicenter-admin.apk"
VERSION_JSON="$DEST_DIR/apk-version.json"
FORCE_UPDATE="${FORCE_UPDATE:-0}"

if [[ ! -f "$SRC" ]]; then
  echo "Missing APK: $SRC"
  echo "Run: flutter build apk --release"
  exit 1
fi

# Refuse publishing debug-signed APKs (causes INSTALL_FAILED_UPDATE_INCOMPATIBLE).
APKSIGNER="$(ls "$HOME"/Android/Sdk/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)"
if [[ -n "$APKSIGNER" ]]; then
  CERT="$("$APKSIGNER" verify --print-certs "$SRC" 2>&1 || true)"
  if echo "$CERT" | grep -qi 'CN=Android Debug'; then
    echo "Refusing to publish debug-signed APK: $SRC"
    echo "Add android/key.properties (release keystore) and rebuild."
    exit 1
  fi
fi

if [[ -z "$VER_NAME" ]]; then
  echo "Could not read version name from pubspec.yaml"
  exit 1
fi

mkdir -p "$DEST_DIR"
rm -f "$DEST_VERSIONED" "$DEST_STABLE"
cp -f "$SRC" "$DEST_VERSIONED"
cp -f "$SRC" "$DEST_STABLE"
chmod 644 "$DEST_VERSIONED" "$DEST_STABLE"

FORCE_JSON=false
if [[ "$FORCE_UPDATE" == "1" || "$FORCE_UPDATE" == "true" ]]; then
  FORCE_JSON=true
fi

cat > "$VERSION_JSON" <<EOF
{
  "version": "${FULL_VER}",
  "versionName": "${VER_NAME}",
  "file": "${VERSIONED_NAME}",
  "downloadName": "${VERSIONED_NAME}",
  "forceUpdate": ${FORCE_JSON},
  "publishedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF
chmod 644 "$VERSION_JSON"

ls -lh "$DEST_VERSIONED" "$DEST_STABLE" "$VERSION_JSON"
echo "Published → staff host: /staff/releases/${VERSIONED_NAME}"
echo "Download as: ${VERSIONED_NAME} via /download/android"
echo "Update mode → $([ "$FORCE_JSON" = true ] && echo FORCE || echo soft/optional) min=${FULL_VER}"
