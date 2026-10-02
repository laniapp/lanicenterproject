#!/usr/bin/env bash
# User-space PATH for iOS tooling installed under Documents/programs
# Usage: source scripts/ios/env.sh
# Or add to ~/.bashrc: source ~/Documents/flutterprojects/lanicenterproject/scripts/ios/env.sh

_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
_PROG="${LANI_PROGRAMS:-$HOME/Documents/programs}"

export PATH="$_PROG/bin:$_PROG/codemagic-cli/bin:$HOME/.local/bin:$PATH"

# Convenience aliases
alias lani-ios-env='echo "gh=$({ command -v gh; } 2>/dev/null)"; echo "app-store-connect=$({ command -v app-store-connect; } 2>/dev/null)"; echo "sideloadly=$_PROG/sideloadly"'

echo "Lani iOS tools on PATH from $_PROG/bin" >&2
command -v gh >/dev/null && gh --version | head -1 >&2 || true
command -v app-store-connect >/dev/null && app-store-connect --version 2>&1 | head -1 >&2 || true
