#!/usr/bin/env bash
# Install “Lani Center Control” on Desktop (+ keep Server Manager alias launching Control).
set -euo pipefail

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
DEPLOY="$(cd "$_SCRIPT_DIR/.." && pwd)"
SERVER_ROOT="$(cd "$DEPLOY/.." && pwd)"
PROJECT_ROOT="$(cd "$SERVER_ROOT/.." && pwd)"
CONTROL_OPEN="$PROJECT_ROOT/tools/lani_control/scripts/open-lani-control.sh"
CONTROL_DESKTOP="$DEPLOY/LaniCenter-Control.desktop"
LEGACY_DESKTOP="$DEPLOY/LaniCenter-ServerManager.desktop"

chmod +x \
  "$CONTROL_OPEN" \
  "$PROJECT_ROOT/tools/lani_control/scripts/build.sh" \
  "$DEPLOY/scripts/open-server-manager.sh" \
  "$DEPLOY/scripts/server-manager.sh" \
  "$DEPLOY/scripts/ops-ctl.sh" \
  "$DEPLOY/scripts/sudo-askpass.sh" \
  "$DEPLOY/scripts/install-desktop-shortcut.sh" \
  "$DEPLOY/scripts/install-autostart.sh" \
  "$DEPLOY/scripts/start-api.sh" \
  "$DEPLOY/scripts/start-tunnel.sh" \
  "$DEPLOY/scripts/load-paths.sh" \
  "$DEPLOY/scripts/apply-paths.sh" \
  "$DEPLOY/scripts/lanicenter-api.sh" 2>/dev/null || true

# Ensure binary exists
if [ ! -x "$PROJECT_ROOT/tools/lani_control/bin/lani-control" ]; then
  echo "Building Lani Control…"
  bash "$PROJECT_ROOT/tools/lani_control/scripts/build.sh" || true
fi

# Patch Control desktop entry
sed -i "s|^Exec=.*|Exec=/bin/bash $CONTROL_OPEN|" "$CONTROL_DESKTOP"
if grep -q '^Path=' "$CONTROL_DESKTOP"; then
  sed -i "s|^Path=.*|Path=$PROJECT_ROOT|" "$CONTROL_DESKTOP"
else
  printf 'Path=%s\n' "$PROJECT_ROOT" >>"$CONTROL_DESKTOP"
fi

# Legacy Server Manager filename → same Control launcher (keep old Name for muscle memory)
cp -f "$CONTROL_DESKTOP" "$LEGACY_DESKTOP"
sed -i 's/^Name=.*/Name=Lani Center Server Manager/' "$LEGACY_DESKTOP"
if grep -q '^Comment=' "$LEGACY_DESKTOP"; then
  sed -i 's|^Comment=.*|Comment=Opens Lani Center Control (replaces the old TUI)|' "$LEGACY_DESKTOP"
else
  printf 'Comment=Opens Lani Center Control (replaces the old TUI)\n' >>"$LEGACY_DESKTOP"
fi

DESKTOP_DIR="${XDG_DESKTOP_DIR:-$HOME/Desktop}"
[ -d "$DESKTOP_DIR" ] || DESKTOP_DIR="$HOME/Desktop"
mkdir -p "$DESKTOP_DIR" "$HOME/.local/share/applications"

DEST_CTRL="$DESKTOP_DIR/LaniCenter-Control.desktop"
APPS_CTRL="$HOME/.local/share/applications/LaniCenter-Control.desktop"
DEST_LEGACY="$DESKTOP_DIR/LaniCenter-ServerManager.desktop"
APPS_LEGACY="$HOME/.local/share/applications/LaniCenter-ServerManager.desktop"

cp -f "$CONTROL_DESKTOP" "$DEST_CTRL"
cp -f "$CONTROL_DESKTOP" "$APPS_CTRL"
# Alias: old desktop filename / name opens Control
cp -f "$LEGACY_DESKTOP" "$DEST_LEGACY"
cp -f "$LEGACY_DESKTOP" "$APPS_LEGACY"
chmod +x "$DEST_CTRL" "$APPS_CTRL" "$DEST_LEGACY" "$APPS_LEGACY"

if command -v gio >/dev/null 2>&1; then
  gio set "$DEST_CTRL" metadata::trusted true 2>/dev/null || true
  gio set "$DEST_LEGACY" metadata::trusted true 2>/dev/null || true
fi

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

ln -sfn deploy/scripts/server-manager.sh "$SERVER_ROOT/server-manager"
ln -sfn deploy/scripts/open-server-manager.sh "$SERVER_ROOT/open-server-manager"
ln -sfn deploy/scripts/ops-ctl.sh "$SERVER_ROOT/ops-ctl"

echo "Installed:"
echo "  Desktop : $DEST_CTRL"
echo "  Apps    : $APPS_CTRL"
echo "  Alias   : $DEST_LEGACY (opens Lani Control)"
echo
echo "Double-click “Lani Center Control” on your Desktop."
