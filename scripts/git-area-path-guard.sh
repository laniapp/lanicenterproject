#!/usr/bin/env bash
# pre-commit: reject staged files outside the current area/* allowlist (workers).
# Owner sessions pass. Install via scripts/install-area-git-hooks.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=area-allowlist.sh
source "$ROOT/scripts/area-allowlist.sh"

if area_is_owner_session; then
  exit 0
fi

branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
area=""
if [[ -n "${LANI_AREA:-}" && "${LANI_AREA}" != "unset" ]]; then
  area="$LANI_AREA"
elif area_from_branch "$branch" >/dev/null; then
  area="$(area_from_branch "$branch")"
else
  echo "area-guard: refuse commit on branch '$branch' — workers must use area/<name> (or set LANI_AREA)." >&2
  exit 1
fi

if ! area_prefixes_for "$area" >/dev/null; then
  echo "area-guard: unknown area '$area'." >&2
  exit 1
fi

# Also require branch matches area (topic area/foo/bar OK)
if ! area_from_branch "$branch" >/dev/null || [[ "$(area_from_branch "$branch")" != "$area" ]]; then
  # Allow LANI_AREA override only if branch is also that area or LANI_AREA set explicitly with matching branch intent
  if [[ "$(area_from_branch "$branch" 2>/dev/null || true)" != "$area" ]]; then
    echo "area-guard: branch '$branch' does not match area '$area'. Checkout area/$area first." >&2
    exit 1
  fi
fi

bad=0
while IFS= read -r -d '' f; do
  rel="${f}"
  if ! area_path_allowed "$area" "$rel"; then
    echo "area-guard: staged file outside area/$area allowlist: $rel" >&2
    bad=1
  fi
done < <(git diff --cached --name-only -z --diff-filter=ACMR)

if [[ "$bad" -ne 0 ]]; then
  echo "area-guard: allowed prefixes for $area:" >&2
  area_prefixes_for "$area" >&2
  exit 1
fi

exit 0
