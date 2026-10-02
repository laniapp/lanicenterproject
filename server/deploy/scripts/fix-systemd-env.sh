#!/usr/bin/env bash
# Fix systemd after a folder move / env cleanup.
# Prefer apply-paths.sh (reads monorepo paths.env).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec "$SCRIPT_DIR/apply-paths.sh"
