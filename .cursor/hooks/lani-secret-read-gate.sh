#!/usr/bin/env bash
set -euo pipefail
input=$(cat || true)

OWNER_USERS="${LANI_OWNER_USERS:-rand}"
is_owner=0
if [[ "${LANI_OWNER:-0}" == "1" ]]; then is_owner=1; fi
IFS=',' read -r -a owners <<< "$OWNER_USERS"
for o in "${owners[@]}"; do
  [[ "${USER:-}" == "$o" ]] && is_owner=1
done

allow() { printf '{"permission":"allow"}\n'; exit 0; }
deny() {
  python3 -c 'import json,sys; print(json.dumps({"permission":"deny","user_message":sys.argv[1]}))' "$1"
  exit 0
}

if [[ "$is_owner" -eq 1 && "${LANI_WORKER:-0}" != "1" ]]; then
  allow
fi

path=$(printf '%s' "$input" | python3 -c 'import json,sys
try:
 d=json.load(sys.stdin)
 print(d.get("file_path") or d.get("path") or "")
except Exception:
 print("")' 2>/dev/null || true)
base=$(basename "$path")
case "$base" in
  .env|.env.*|*.jks|key.properties|*.pfx|*.p12|id_rsa|id_ed25519|*.pem)
    deny "Workers cannot read secret/credential files ($base)."
    ;;
esac
case "$path" in
  */.ssh/*|/Users/rand/*)
    deny "Workers cannot read owner home or SSH paths."
    ;;
esac

allow
