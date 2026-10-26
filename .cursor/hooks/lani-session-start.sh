#!/usr/bin/env bash
set -euo pipefail
cat >/dev/null || true

OWNER_USERS="${LANI_OWNER_USERS:-rand}"
is_owner=0
if [[ "${LANI_OWNER:-0}" == "1" ]]; then
  is_owner=1
fi
IFS=',' read -r -a owners <<< "$OWNER_USERS"
for o in "${owners[@]}"; do
  if [[ "${USER:-}" == "$o" ]]; then
    is_owner=1
  fi
done

if [[ "$is_owner" -eq 1 && "${LANI_WORKER:-0}" != "1" ]]; then
  printf '{"additional_context":"Lani owner session: full access. Prefer area/* branches and docs/AREA_WORKERS.md when delegating."}\n'
  exit 0
fi

AREA="${LANI_AREA:-unset}"
printf '{"additional_context":"LANI WORKER MODE active (USER=%s). Area=%s. Read docs/AREA_WORKERS.md and docs/WORKER_ACCOUNT_LOCKDOWN.md. Stay on area/%s; edit only that area paths. No other repos, no secrets, no force-push main, no production server deploy unless roster assigns area/server. Run buyer UI with flutter run on the iOS Simulator."}\n' "${USER:-}" "$AREA" "$AREA"
