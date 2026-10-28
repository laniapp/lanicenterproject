#!/usr/bin/env bash
set -euo pipefail
input=$(cat || true)

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=../../scripts/area-allowlist.sh
source "$ROOT/scripts/area-allowlist.sh"

allow() { printf '{"permission":"allow"}\n'; exit 0; }
deny() {
  python3 -c 'import json,sys; print(json.dumps({"permission":"deny","user_message":sys.argv[1]}))' "$1"
  exit 0
}

if area_is_owner_session; then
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
  *'/users/rand/'*|*' ~/.ssh'*|*'/.ssh/'*|*'.env '*|*'key.properties'*|*.jks*|*.pfx*|*'id_rsa'*|*'id_ed25519'*)
    deny "Workers cannot access owner home, SSH keys, or secret credential files."
    ;;
esac

case "$lower" in
  *'sudo '*|*'rm -rf /'*|*'diskutil'*|*'dscl '*|*'security delete'*)
    deny "Blocked system/admin command for worker session."
    ;;
esac

# Resolve claimed area
area=""
if [[ -n "${LANI_AREA:-}" && "${LANI_AREA}" != "unset" ]]; then
  area="$LANI_AREA"
else
  area="$(area_resolve_active 2>/dev/null || true)"
fi

# Block checkout/switch to other areas or main
if [[ "$lower" =~ git[[:space:]]+(checkout|switch) ]]; then
  target=""
  target=$(printf '%s' "$cmd" | python3 -c '
import re,sys
s=sys.stdin.read()
# last non-flag token often the branch
parts=s.split()
skip=set(["git","checkout","switch","-b","-B","-c","-C","--","--track","-t","-f","--force","--orphan","--detach"])
cands=[p for p in parts if p not in skip and not p.startswith("-")]
print(cands[-1] if cands else "")
' 2>/dev/null || true)
  if [[ -n "$target" ]]; then
    if [[ "$target" == "main" || "$target" == "master" || "$target" == "origin/main" || "$target" == "origin/master" ]]; then
      deny "Workers cannot checkout main. Stay on your claimed area/* branch."
    fi
    if [[ "$target" =~ ^area/ ]] || [[ "$target" =~ ^origin/area/ ]]; then
      t="${target#origin/}"
      t_area="$(area_from_branch "$t" 2>/dev/null || true)"
      if [[ -n "$area" && -n "$t_area" && "$t_area" != "$area" ]]; then
        deny "Workers cannot switch to area/$t_area — claimed area is $area only."
      fi
    fi
  fi
fi

# Block staging/committing obvious foreign trees when area known
if [[ -n "$area" ]]; then
  case "$lower" in
    *'git add '*|*'git commit '*|*'git rm '*|*'git mv '*)
      foreign=""
      for other in server buyer supplier admin pos design support; do
        [[ "$other" == "$area" ]] && continue
        while IFS= read -r pref; do
          pref="${pref%/}"
          if printf '%s' "$lower" | grep -Eq "(^|[[:space:]\"'/])${pref}(/|[[:space:]\"']|$)"; then
            foreign="$pref"
            break 2
          fi
        done < <(area_prefixes_for "$other" 2>/dev/null || true)
      done
      if [[ -n "$foreign" ]]; then
        deny "Workers in area/$area cannot touch path $foreign (out of allowlist)."
      fi
      # Block meta writes
      if printf '%s' "$lower" | grep -Eq '(^|[[:space:]\"])\.cursor/|docs/area_workers\.md|docs/owner_member_control\.md|docs/worker_account'; then
        deny "Workers cannot modify .cursor/ or owner/roster control docs."
      fi
      ;;
  esac
fi

allow
