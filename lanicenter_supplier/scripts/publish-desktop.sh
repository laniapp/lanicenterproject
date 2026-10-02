#!/usr/bin/env bash
# Copy a desktop build into seller releases (Windows / macOS / Linux).
# Usage: ./scripts/publish-desktop.sh windows|macos|linux /path/to/artifact
# Do not run unless explicitly asked to publish a release build.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../../server/deploy/scripts/load-paths.sh
source "$(cd "$ROOT/../server/deploy/scripts" && pwd)/load-paths.sh"
SERVER_ROOT="${LANICENTER_SERVER_ROOT}"
PLATFORM="${1:-}"
SRC="${2:-}"
DEST_DIR="$SERVER_ROOT/public/seller/releases"

case "$PLATFORM" in
  windows) DEST_NAME="lanicenter-supplier-windows.exe" ;;
  macos) DEST_NAME="lanicenter-supplier-macos.dmg" ;;
  linux) DEST_NAME="lanicenter-supplier-linux.deb" ;;
  *)
    echo "Usage: $0 windows|macos|linux /path/to/artifact"
    exit 1
    ;;
esac

if [[ -z "$SRC" || ! -f "$SRC" ]]; then
  echo "Missing artifact: ${SRC:-<path>}"
  exit 1
fi

mkdir -p "$DEST_DIR"
# Preserve extension if source already matches expected names; otherwise use DEST_NAME.
ext="${SRC##*.}"
case "$PLATFORM" in
  windows)
    if [[ "$ext" == "zip" ]]; then DEST_NAME="lanicenter-supplier-windows.zip"; fi
    if [[ "$ext" == "exe" ]]; then DEST_NAME="lanicenter-supplier-windows.exe"; fi
    ;;
  macos)
    if [[ "$ext" == "zip" ]]; then DEST_NAME="lanicenter-supplier-macos.zip"; fi
    ;;
  linux)
    if [[ "$ext" == "zip" ]]; then DEST_NAME="lanicenter-supplier-linux.zip"; fi
    if [[ "$ext" == "AppImage" || "$ext" == "appimage" ]]; then DEST_NAME="lanicenter-supplier-linux.AppImage"; fi
    if [[ "$ext" == "deb" ]]; then DEST_NAME="lanicenter-supplier-linux.deb"; fi
    ;;
esac

DEST="$DEST_DIR/$DEST_NAME"
cp -f "$SRC" "$DEST"
chmod 644 "$DEST"
ls -lh "$DEST"
echo "Published → /seller/releases/${DEST_NAME} (download via /download/${PLATFORM})"
