#!/usr/bin/env bash
# Lani Supplier release installer.
# Builds the optimized release for this computer, installs it, and opens it.
# Run again after a change. Do not use flutter run.
#
#   ./scripts/install-lani-supplier.sh
#
# macOS  → Lani Supplier.app in /Applications (or ~/Applications) and a .dmg
# Windows → zip of the release folder, then the .exe
# Linux  → zip of the release bundle, then the binary
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

case "$(uname -s)" in
  Darwin) PLATFORM=macos ;;
  Linux) PLATFORM=linux ;;
  MINGW*|MSYS*|CYGWIN*) PLATFORM=windows ;;
  *)
    echo "This computer is not macOS, Windows, or Linux."
    exit 1
    ;;
esac

echo "Building Lani Supplier release for ${PLATFORM}..."
case "$PLATFORM" in
  macos) flutter build macos --release ;;
  windows) flutter build windows --release ;;
  linux) flutter build linux --release ;;
esac

DIST="$ROOT/build/dist"
mkdir -p "$DIST"

install_macos() {
  local app="$ROOT/build/macos/Build/Products/Release/Lani Supplier.app"
  if [[ ! -d "$app" ]]; then
    echo "Release app was not produced."
    exit 1
  fi
  local stage
  stage="$(mktemp -d)"
  cp -R "$app" "$stage/"
  ln -s /Applications "$stage/Applications"
  local dmg="$DIST/lanicenter-supplier-macos.dmg"
  rm -f "$dmg"
  hdiutil create -volname "Lani Supplier" -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null
  rm -rf "$stage"

  local dest="/Applications/Lani Supplier.app"
  if [[ ! -w /Applications ]]; then
    mkdir -p "$HOME/Applications"
    dest="$HOME/Applications/Lani Supplier.app"
  fi
  rm -rf "$dest"
  cp -R "$app" "$dest"
  xattr -dr com.apple.quarantine "$dest" 2>/dev/null || true
  echo "Installed ${dest}"
  echo "Installer ${dmg}"
  open "$dest"
}

install_windows() {
  local rel="$ROOT/build/windows/x64/runner/Release"
  if [[ ! -d "$rel" ]]; then
    echo "Release folder was not produced."
    exit 1
  fi
  local zip="$DIST/lanicenter-supplier-windows.zip"
  rm -f "$zip"
  (cd "$rel" && powershell.exe -NoProfile -Command "Compress-Archive -Path * -DestinationPath '$zip' -Force")
  local exe
  exe="$(find "$rel" -maxdepth 1 -name '*.exe' | head -n 1)"
  echo "Installer ${zip}"
  if [[ -n "$exe" ]]; then
    echo "Starting ${exe}"
    "$exe" &
  fi
}

install_linux() {
  local rel="$ROOT/build/linux/x64/release/bundle"
  if [[ ! -d "$rel" ]]; then
    echo "Release bundle was not produced."
    exit 1
  fi
  local zip="$DIST/lanicenter-supplier-linux.zip"
  rm -f "$zip"
  (cd "$rel" && zip -qr "$zip" .)
  local bin="$rel/lanicenter_supplier"
  echo "Installer ${zip}"
  if [[ -x "$bin" ]]; then
    echo "Starting ${bin}"
    "$bin" &
  fi
}

case "$PLATFORM" in
  macos) install_macos ;;
  windows) install_windows ;;
  linux) install_linux ;;
esac
