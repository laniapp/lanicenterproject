#!/usr/bin/env bash
# Open Sana Center Server Manager in a NEW terminal window (app-like).
# Usage: ./deploy/scripts/open-server-manager.sh

set -euo pipefail

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
MANAGER="$_SCRIPT_DIR/server-manager.sh"
TITLE="Sana Center Server Manager"

# Keep window open if the manager ever exits unexpectedly
HOLD='echo; read -r -p "Press Enter to close this window…" _'
CMD="bash \"$MANAGER\" menu; ec=\$?; if [ \$ec -ne 0 ]; then echo; echo \"Exited with code \$ec\"; $HOLD; fi"

open_gnome() {
  gnome-terminal --title="$TITLE" --geometry=108x34 -- bash -lc "$CMD"
}

open_xdg() {
  x-terminal-emulator -T "$TITLE" -e bash -lc "$CMD"
}

open_konsole() {
  konsole --new-tab -p tabtitle="$TITLE" -e bash -lc "$CMD"
}

open_xfce() {
  xfce4-terminal --title="$TITLE" --geometry=108x34 -e "bash -lc '$CMD'"
}

if command -v gnome-terminal >/dev/null 2>&1; then
  open_gnome &
elif command -v x-terminal-emulator >/dev/null 2>&1; then
  open_xdg &
elif command -v konsole >/dev/null 2>&1; then
  open_konsole &
elif command -v xfce4-terminal >/dev/null 2>&1; then
  open_xfce &
else
  echo "No GUI terminal found — running in this terminal."
  exec bash "$MANAGER" menu
fi
disown >/dev/null 2>&1 || true
echo "Opened: $TITLE"
