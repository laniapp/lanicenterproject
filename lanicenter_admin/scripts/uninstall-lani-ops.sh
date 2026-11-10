#!/usr/bin/env bash
# Removes the installed Lani OPS app from this computer.
# Does not delete the project folder or your Lani Center account.
set -euo pipefail

case "$(uname -s)" in
  Darwin)
    removed=0
    for dest in "/Applications/Lani OPS.app" "$HOME/Applications/Lani OPS.app"; do
      if [[ -d "$dest" ]]; then
        rm -rf "$dest"
        echo "Removed ${dest}"
        removed=1
      fi
    done
    if [[ "$removed" -eq 0 ]]; then
      echo "Lani OPS is not installed in Applications."
      exit 1
    fi
    ;;
  Linux)
    removed=0
    for dest in "/opt/lani-ops" "$HOME/.local/share/lani-ops" "$HOME/Applications/Lani OPS"; do
      if [[ -d "$dest" ]]; then
        rm -rf "$dest"
        echo "Removed ${dest}"
        removed=1
      fi
    done
    if [[ "$removed" -eq 0 ]]; then
      echo "Lani OPS is not installed."
      exit 1
    fi
    ;;
  MINGW*|MSYS*|CYGWIN*)
    echo "On Windows, use Settings → Apps → Lani OPS, or Uninstall inside the app."
    exit 1
    ;;
  *)
    echo "This computer is not macOS, Windows, or Linux."
    exit 1
    ;;
esac
