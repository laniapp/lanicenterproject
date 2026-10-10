#!/usr/bin/env bash
# Install “Lani Center Server Manager” on Desktop + app menu.
set -euo pipefail

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
DEPLOY="$(cd "$_SCRIPT_DIR/.." && pwd)"
SRC_DESKTOP="$DEPLOY/LaniCenter-ServerManager.desktop"
OPEN="$DEPLOY/scripts/open-server-manager.sh"
MANAGER="$DEPLOY/scripts/server-manager.sh"

chmod +x "$OPEN" "$MANAGER" "$_SCRIPT_DIR/install-desktop-shortcut.sh"

DESKTOP_DIR="${XDG_DESKTOP_DIR:-$HOME/Desktop}"
[ -d "$DESKTOP_DIR" ] || DESKTOP_DIR="$HOME/Desktop"
mkdir -p "$DESKTOP_DIR" "$HOME/.local/share/applications"

DEST_DESKTOP="$DESKTOP_DIR/LaniCenter-ServerManager.desktop"
DEST_APPS="$HOME/.local/share/applications/LaniCenter-ServerManager.desktop"

# Remove mistaken / pre-Lani shortcuts if present
rm -f "$DESKTOP_DIR/LaniCenter-Hosting.desktop" \
      "$HOME/.local/share/applications/LaniCenter-Hosting.desktop" \
      "$DEPLOY/LaniCenter-Hosting.desktop" \
      "$DESKTOP_DIR/SanaCenter-ServerManager.desktop" \
      "$HOME/.local/share/applications/SanaCenter-ServerManager.desktop" \
      "$DEPLOY/SanaCenter-ServerManager.desktop"

cp -f "$SRC_DESKTOP" "$DEST_DESKTOP"
cp -f "$SRC_DESKTOP" "$DEST_APPS"
chmod +x "$DEST_DESKTOP" "$DEST_APPS"

if command -v gio >/dev/null 2>&1; then
  gio set "$DEST_DESKTOP" metadata::trusted true 2>/dev/null || true
fi

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

echo "Installed:"
echo "  Desktop : $DEST_DESKTOP"
echo "  Apps    : $DEST_APPS"
echo
echo "Double-click “Lani Center Server Manager” on your Desktop."
