#!/usr/bin/env bash
# Injected at Cursor session start for worker Mac accounts (copy to ~/.cursor/hooks/).
set -euo pipefail
cat >/dev/null || true
AREA="${LANI_AREA:-unset}"
PREFIXES="(set LANI_AREA)"
if git rev-parse --show-toplevel >/dev/null 2>&1; then
  ROOT="$(git rev-parse --show-toplevel)"
  if [[ -f "$ROOT/scripts/area-allowlist.sh" ]]; then
    # shellcheck source=/dev/null
    source "$ROOT/scripts/area-allowlist.sh"
    if [[ "$AREA" != "unset" ]] && area_prefixes_for "$AREA" >/dev/null 2>&1; then
      PREFIXES="$(area_prefixes_for "$AREA" | tr '\n' ' ')"
    fi
  fi
fi
python3 -c 'import json,sys
area,prefs=sys.argv[1],sys.argv[2]
msg=("LANI WORKER MODE. Area=%s. Write ONLY: %s. "
     "Stay on branch area/%s. Read docs/AREA_WORKERS.md, docs/WORKER_ACCOUNT_LOCKDOWN.md, docs/OWNER_MEMBER_CONTROL.md. "
     "No other areas, no .cursor writes, no secrets, no force-push main.") % (area, prefs, area)
print(json.dumps({"additional_context": msg}))
' "$AREA" "$PREFIXES"
