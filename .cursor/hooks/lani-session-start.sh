#!/usr/bin/env bash
set -euo pipefail
cat >/dev/null || true

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=../../scripts/area-allowlist.sh
source "$ROOT/scripts/area-allowlist.sh" 2>/dev/null || true

if area_is_owner_session 2>/dev/null; then
  printf '%s\n' '{"additional_context":"Lani OWNER session: full cross-area access. Assign work in docs/AREA_WORKERS.md; operate members via docs/OWNER_MEMBER_CONTROL.md. Prefer area/* branches when editing product code."}'
  exit 0
fi

AREA="${LANI_AREA:-}"
if [[ -z "$AREA" || "$AREA" == "unset" ]]; then
  AREA="$(area_resolve_active 2>/dev/null || echo unset)"
fi

PREFIXES=""
if [[ "$AREA" != "unset" ]] && area_prefixes_for "$AREA" >/dev/null 2>&1; then
  PREFIXES="$(area_prefixes_for "$AREA" | tr '\n' ' ')"
fi

python3 -c 'import json,sys
area,prefs=sys.argv[1],sys.argv[2]
msg=("LANI WORKER MODE. Area=%s. Write ONLY: %s. "
     "Branch must be area/%s (or topic off it). "
     "Read docs/AREA_WORKERS.md, docs/WORKER_ACCOUNT_LOCKDOWN.md, docs/OWNER_MEMBER_CONTROL.md. "
     "No other areas, no .cursor/ writes, no secrets, no force-push main, no checkout main.") % (area, prefs or "(set LANI_AREA)", area)
print(json.dumps({"additional_context": msg}))
' "$AREA" "$PREFIXES"
