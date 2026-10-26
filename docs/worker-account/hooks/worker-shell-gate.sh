#!/usr/bin/env bash
# Deny dangerous shell for worker accounts. Reads JSON from stdin.
set -euo pipefail
input=$(cat || true)
cmd=$(printf '%s' "$input" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("command") or d.get("cmd") or "")' 2>/dev/null || true)

deny() {
  printf '{"permission":"deny","user_message":%s}\n' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1")"
  exit 0
}

allow() {
  printf '{"permission":"allow"}\n'
  exit 0
}

# Patterns that must never run on a worker account
lower=$(printf '%s' "$cmd" | tr '[:upper:]' '[:lower:]')

case "$lower" in
  *'git push --force'*|*'git push -f'*|*'--force-with-lease'*'main'*|*'reset --hard'*'origin/main'*)
    deny "Workers cannot force-push or hard-reset main."
    ;;
esac

case "$lower" in
  *'/users/rand'*|*'~rand'*|*'/.ssh'*|*'.env'*|*'key.properties'*|*.jks*|*.pfx*)
    deny "Workers cannot touch owner home, SSH keys, or secret files."
    ;;
esac

case "$lower" in
  *'rm -rf /'*|*'diskutil'*|*'dscl '*|*'sudo '*|*'security delete'*|*'curl '*'| sh'*|*'wget '*'| sh'*)
    deny "Blocked dangerous system command for worker account."
    ;;
esac

allow
