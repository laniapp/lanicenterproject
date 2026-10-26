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

# Owner unrestricted (unless forced worker)
if [[ "$is_owner" -eq 1 && "${LANI_WORKER:-0}" != "1" ]]; then
  allow
fi

cmd=$(printf '%s' "$input" | python3 -c 'import json,sys
try:
 d=json.load(sys.stdin)
 print(d.get("command") or d.get("cmd") or "")
except Exception:
 print("")' 2>/dev/null || true)
lower=$(printf '%s' "$cmd" | tr '[:upper:]' '[:lower:]')

case "$lower" in
  *'git push --force'*|*'git push -f'*|*'git push --force-with-lease origin main'*|*'git push --force-with-lease origin master'*)
    deny "Workers cannot force-push (especially main)."
    ;;
esac

case "$lower" in
  *'/users/rand/'*|*' ~/.ssh'*|*'/.ssh/'*|*'.env '*|*'.env\n'*|*'key.properties'*|*.jks*|*.pfx*|*'id_rsa'*|*'id_ed25519'*)
    deny "Workers cannot access owner home, SSH keys, or secret credential files."
    ;;
esac

case "$lower" in
  *'sudo '*|*'rm -rf /'*|*'diskutil'*|*'dscl '*|*'security delete'*)
    deny "Blocked system/admin command for worker session."
    ;;
esac

allow
