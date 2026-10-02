#!/usr/bin/env bash
# Opens Lani Control (replaces the old Server Manager terminal TUI).
set -euo pipefail

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
# shellcheck source=./load-paths.sh
source "$_SCRIPT_DIR/load-paths.sh" >/dev/null 2>&1 || true

CONTROL_OPEN="${LANICENTER_PROJECT_ROOT:-}/tools/lani_control/scripts/open-lani-control.sh"
CONTROL_BIN="${LANICENTER_PROJECT_ROOT:-}/tools/lani_control/bin/lani-control"
ASKPASS="${LANICENTER_PROJECT_ROOT:-}/server/deploy/scripts/sudo-askpass.sh"

export LD_LIBRARY_PATH="${HOME}/.local/lib:${LD_LIBRARY_PATH:-}"
if [ -x "$ASKPASS" ]; then
  export SUDO_ASKPASS="$ASKPASS"
  export LANICENTER_ASKPASS=1
fi

if [ -x "$CONTROL_OPEN" ]; then
  nohup bash "$CONTROL_OPEN" >/dev/null 2>&1 &
  disown >/dev/null 2>&1 || true
  echo "Opened: Lani Center Control"
  exit 0
fi
if [ -x "$CONTROL_BIN" ]; then
  nohup env SUDO_ASKPASS="${SUDO_ASKPASS:-}" LANICENTER_ASKPASS=1 "$CONTROL_BIN" >/dev/null 2>&1 &
  disown >/dev/null 2>&1 || true
  echo "Opened: Lani Center Control"
  exit 0
fi

# Fallback: legacy TUI in a terminal
MANAGER="$_SCRIPT_DIR/server-manager.sh"
TITLE="Lani Center Server Manager (legacy)"
HOLD='echo; read -r -p "Press Enter to close this window…" _'
CMD="bash \"$MANAGER\" menu; ec=\$?; if [ \$ec -ne 0 ]; then echo; echo \"Exited with code \$ec\"; $HOLD; fi"

_launch() { nohup "$@" >/dev/null 2>&1 & disown >/dev/null 2>&1 || true; }

if command -v xfce4-terminal >/dev/null 2>&1; then
  _launch xfce4-terminal -T "$TITLE" -e "bash -lc $(printf %q "$CMD")"
elif command -v konsole >/dev/null 2>&1; then
  _launch konsole --separate -p "tabtitle=${TITLE// /-}" -e bash -lc "$CMD"
elif command -v gnome-terminal >/dev/null 2>&1; then
  _launch gnome-terminal --title="$TITLE" --geometry=108x34 -- bash -lc "$CMD"
else
  exec bash "$MANAGER" menu
fi
echo "Opened legacy TUI (build tools/lani_control for the desktop app)."
