#!/usr/bin/env bash
# Deny dangerous / cross-area shell for worker accounts. Reads JSON from stdin.
set -euo pipefail

# Prefer repo scripts when cwd is the clone
ROOT=""
if git rev-parse --show-toplevel >/dev/null 2>&1; then
  ROOT="$(git rev-parse --show-toplevel)"
fi
if [[ -n "$ROOT" && -f "$ROOT/scripts/area-allowlist.sh" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT/scripts/area-allowlist.sh"
fi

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

area="${LANI_AREA:-}"
if [[ -z "$area" || "$area" == "unset" ]] && type area_resolve_active >/dev/null 2>&1; then
  area="$(area_resolve_active 2>/dev/null || true)"
fi

if [[ "$lower" =~ git[[:space:]]+(checkout|switch) ]]; then
  if printf '%s' "$lower" | grep -Eq '(^|[[:space:]])(main|master|origin/main|origin/master)([[:space:]]|$)'; then
    deny "Workers cannot checkout main."
  fi
  if [[ -n "$area" ]] && type area_from_branch >/dev/null 2>&1; then
    for tok in $cmd; do
      if [[ "$tok" =~ ^area/ ]] || [[ "$tok" =~ ^origin/area/ ]]; then
        t="${tok#origin/}"
        ta="$(area_from_branch "$t" 2>/dev/null || true)"
        if [[ -n "$ta" && "$ta" != "$area" ]]; then
          deny "Workers cannot switch to area/$ta — claimed area is $area."
        fi
      fi
    done
  fi
fi

if [[ -n "$area" ]] && type area_prefixes_for >/dev/null 2>&1; then
  case "$lower" in
    *'git add '*|*'git commit '*|*'git rm '*|*'git mv '*)
      for other in server buyer supplier admin pos design support; do
        [[ "$other" == "$area" ]] && continue
        while IFS= read -r pref; do
          pref="${pref%/}"
          if printf '%s' "$lower" | grep -Eq "(^|[[:space:]\"'/])${pref}(/|[[:space:]\"']|$)"; then
            deny "Workers in area/$area cannot touch $pref."
          fi
        done < <(area_prefixes_for "$other" 2>/dev/null || true)
      done
      if printf '%s' "$lower" | grep -Eq '\.cursor/|docs/area_workers\.md'; then
        deny "Workers cannot modify .cursor/ or roster docs."
      fi
      ;;
  esac
fi

allow
