#!/usr/bin/env bash
# Graphical password prompt for sudo -A (used by Lani Control / ops-ctl without a TTY).
# Prints the password on stdout; exit non-zero on cancel.
set -euo pipefail

PROMPT="${1:-[sudo] password for ${USER}:}"
TITLE="Lani Center — authentication required"

if command -v zenity >/dev/null 2>&1; then
  zenity --password --title="$TITLE" --text="$PROMPT" 2>/dev/null
  exit $?
fi
if command -v kdialog >/dev/null 2>&1; then
  kdialog --title "$TITLE" --password "$PROMPT" 2>/dev/null
  exit $?
fi
if command -v yad >/dev/null 2>&1; then
  yad --entry --hide-text --title="$TITLE" --text="$PROMPT" --width=360 2>/dev/null
  exit $?
fi
if command -v ssh-askpass >/dev/null 2>&1; then
  ssh-askpass "$PROMPT" 2>/dev/null
  exit $?
fi
if command -v ksshaskpass >/dev/null 2>&1; then
  ksshaskpass "$PROMPT" 2>/dev/null
  exit $?
fi

echo "No graphical askpass (install zenity or ssh-askpass)." >&2
exit 1
