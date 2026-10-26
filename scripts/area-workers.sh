#!/usr/bin/env bash
# Print area branch + roster status for Lani Center.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "== Remote branches (expect main + area/* only) =="
git ls-remote --heads origin 2>/dev/null | awk '{print $2}' | sed 's#refs/heads/##' | sort
echo

echo "== Local area branches =="
git branch --list 'area/*' -vv || true
echo

ROSTER="$ROOT/docs/AREA_WORKERS.md"
if [[ -f "$ROSTER" ]]; then
  echo "== Roster (from docs/AREA_WORKERS.md) =="
  # Print the markdown table rows that look like area assignments
  awk '
    /^\| Area / {show=1}
    show && /^\|/ {print}
    show && /^$/ {exit}
  ' "$ROSTER"
  echo
  echo "Edit assignments in: docs/AREA_WORKERS.md"
else
  echo "Missing docs/AREA_WORKERS.md"
  exit 1
fi
