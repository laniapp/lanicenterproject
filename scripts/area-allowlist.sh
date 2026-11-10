#!/usr/bin/env bash
# Single source of truth: area name → allowed write path prefixes (repo-relative).
# Sourced by hooks and git-area-path-guard.sh
# Usage:
#   source scripts/area-allowlist.sh
#   area_prefixes_for buyer   → prints prefixes one per line
#   area_path_allowed buyer path/to/file → exit 0/1
#   area_from_branch area/buyer/foo → buyer

area_prefixes_for() {
  case "$1" in
    server)   printf '%s\n' 'server/' ;;
    buyer)    printf '%s\n' 'lanicenter/' ;;
    supplier) printf '%s\n' 'lanicenter_supplier/' ;;
    admin)    printf '%s\n' 'lanicenter_admin/' ;;
    pos)      printf '%s\n' 'lanicenter_pos/' 'packages/lani_pos/' ;;
    design)   printf '%s\n' 'packages/lani_design/' ;;
    support)  printf '%s\n' 'lanicenter_support/' ;;
    site)     printf '%s\n' 'server/site-pages/' ;;
    *)        return 1 ;;
  esac
}

area_from_branch() {
  # Portable (bash 3.2 / zsh): area/<name> or area/<name>/topic → name
  local b="${1:-}"
  case "$b" in
    area/*)
      b="${b#area/}"
      printf '%s\n' "${b%%/*}"
      return 0
      ;;
  esac
  return 1
}

# Returns 0 if path is under an allowed prefix for area.
area_path_allowed() {
  local area="$1" rel="$2"
  rel="${rel#./}"
  local p
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    if [[ "$rel" == "$p"* ]] || [[ "$rel" == "${p%/}" ]]; then
      return 0
    fi
  done < <(area_prefixes_for "$area")
  return 1
}

area_is_owner_session() {
  if [[ "${LANI_OWNER:-0}" == "1" && "${LANI_WORKER:-0}" != "1" ]]; then
    return 0
  fi
  if [[ "${LANI_WORKER:-0}" == "1" ]]; then
    return 1
  fi
  local OWNER_USERS="${LANI_OWNER_USERS:-rand}"
  local o
  IFS=',' read -r -a _owners <<< "$OWNER_USERS"
  for o in "${_owners[@]}"; do
    [[ "${USER:-}" == "$o" ]] && return 0
  done
  return 1
}

# Resolve active area: LANI_AREA wins, else current git branch.
area_resolve_active() {
  if [[ -n "${LANI_AREA:-}" && "${LANI_AREA}" != "unset" ]]; then
    printf '%s\n' "$LANI_AREA"
    return 0
  fi
  local b
  b="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  area_from_branch "$b"
}
