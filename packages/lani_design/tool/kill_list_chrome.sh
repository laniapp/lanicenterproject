#!/usr/bin/env bash
# Lani Design v2 — chrome kill-list audit.
# Exit 1 if in-scope app trees still invent chrome (raw Material / Fresnel panes).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
FAIL=0

targets=(
  "$ROOT/lanicenter/lib"
  "$ROOT/lanicenter_supplier/lib"
  "$ROOT/lanicenter_admin/lib"
  "$ROOT/lanicenter_pos/lib"
  "$ROOT/packages/lani_pos/lib"
  "$ROOT/lanicenter_support"
)

patterns=(
  'ElevatedButton\('
  'OutlinedButton\('
  'FloatingActionButton\('
  'FilterChip\('
  'ChoiceChip\('
  'showModalBottomSheet\('
  'AlertDialog\('
)

echo "=== Lani Design v2 kill-list ==="
echo "Root: $ROOT"

for dir in "${targets[@]}"; do
  if [[ ! -d "$dir" ]]; then
    echo "SKIP missing: $dir"
    continue
  fi
  echo "--- $dir"
  for pat in "${patterns[@]}"; do
    matches=$(rg -n --glob '*.dart' "$pat" "$dir" 2>/dev/null || true)
    if [[ -n "$matches" ]]; then
      echo "FAIL /$pat/"
      echo "$matches" | head -40
      FAIL=1
    fi
  done
  matches=$(rg -n --glob '*.dart' 'GlassSurface\(' "$dir" 2>/dev/null || true)
  if [[ -n "$matches" ]]; then
    echo "FAIL Fresnel GlassSurface (use SwiftUI native / M3 solid):"
    echo "$matches" | head -40
    FAIL=1
  fi
done

if [[ "$FAIL" -ne 0 ]]; then
  echo "=== FAIL: kill-list findings remain ==="
  exit 1
fi
echo "=== PASS ==="
exit 0
