#!/usr/bin/env bash
# Trigger GitHub Actions "iOS IPA (Sideloadly)" and download IPA artifacts.
# Requires: gh auth login (once), repo pushed to GitHub.
#
# Usage:
#   ./scripts/ios/trigger-github-sideload.sh lanicenter
#   ./scripts/ios/trigger-github-sideload.sh all
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/scripts/ios/env.sh" 2>/dev/null || true

normalize_app() {
  case "$1" in
    lanicenter|buyer) echo lanicenter ;;
    lanicenter_supplier|supplier) echo lanicenter_supplier ;;
    lanicenter_admin|admin) echo lanicenter_admin ;;
    *) return 1 ;;
  esac
}

usage() {
  echo "Usage: $0 <lanicenter|lanicenter_supplier|lanicenter_admin|buyer|supplier|admin|all>" >&2
  exit 1
}

ARG="${1:-}"
[[ -n "$ARG" ]] || usage

if ! command -v gh >/dev/null; then
  echo "gh not found. source scripts/ios/env.sh first." >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "Run once: gh auth login" >&2
  exit 1
fi

cd "$ROOT"
OUT="$ROOT/build/ios-sideload"
mkdir -p "$OUT"

# Resolve a newly dispatched run whose job name contains $app, created at/after $since (ISO8601 UTC).
find_run_id() {
  local app="$1"
  local since="$2"
  local cand name expect
  expect="Build ${app} unsigned IPA"
  for cand in $(gh run list --workflow=ios-sideload.yml --limit 15 --json databaseId,createdAt \
      --jq "[.[] | select(.createdAt >= \"$since\") | .databaseId] | .[]"); do
    name="$(gh run view "$cand" --json jobs --jq '.jobs[0].name // empty' 2>/dev/null || true)"
    # Exact job name — do not substring-match "lanicenter" inside "lanicenter_admin".
    if [[ "$name" == "$expect" ]]; then
      echo "$cand"
      return 0
    fi
  done
  return 1
}

wait_for_run_id() {
  local app="$1"
  local since="$2"
  local i rid=""
  for i in $(seq 1 45); do
    if rid="$(find_run_id "$app" "$since")"; then
      echo "$rid"
      return 0
    fi
    sleep 2
  done
  return 1
}

download_ipa() {
  local app="$1"
  local rid="$2"
  local dest="$OUT/$app"
  mkdir -p "$dest"
  # Clear prior artifact dirs for this app so sizes are unambiguous
  rm -rf "$dest"/*
  gh run download "$rid" -D "$dest"
  echo "Artifacts for $app in $dest"
  find "$dest" -type f -name '*.ipa' -exec ls -lah {} \;
}

run_one() {
  local APP="$1"
  local before rid
  before="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "Dispatching iOS IPA (Sideloadly) for $APP ..."
  gh workflow run ios-sideload.yml -f "app=$APP"

  echo "Waiting for run to appear..."
  rid="$(wait_for_run_id "$APP" "$before")" || {
    echo "Could not find workflow run for $APP" >&2
    exit 1
  }
  echo "Run id: $rid  ($APP)"
  echo "URL: https://github.com/Randbahadin/lanicenterproject/actions/runs/$rid"
  gh run watch "$rid" --exit-status
  download_ipa "$APP" "$rid"
}

if [[ "$ARG" == all ]]; then
  APPS=(lanicenter lanicenter_supplier lanicenter_admin)
  DECLARED_BEFORE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for APP in "${APPS[@]}"; do
    echo "Dispatching iOS IPA (Sideloadly) for $APP ..."
    gh workflow run ios-sideload.yml -f "app=$APP"
    sleep 2
  done

  echo "Resolving run IDs..."
  declare -A RUN_BY_APP=()
  for APP in "${APPS[@]}"; do
    RID="$(wait_for_run_id "$APP" "$DECLARED_BEFORE")" || {
      echo "Could not resolve run for $APP" >&2
      exit 1
    }
    RUN_BY_APP["$APP"]="$RID"
    echo "$APP -> run $RID (https://github.com/Randbahadin/lanicenterproject/actions/runs/$RID)"
  done

  FAIL=0
  for APP in "${APPS[@]}"; do
    RID="${RUN_BY_APP[$APP]}"
    echo ""
    echo "Watching $APP (run $RID)..."
    if gh run watch "$RID" --exit-status; then
      download_ipa "$APP" "$RID"
    else
      echo "FAILED $APP (run $RID)" >&2
      FAIL=1
    fi
  done
  [[ "$FAIL" -eq 0 ]] || exit 1
else
  APP="$(normalize_app "$ARG")" || usage
  run_one "$APP"
fi

echo ""
echo "Artifacts in $OUT"
find "$OUT" -type f -name '*.ipa' -exec ls -lah {} \;
echo ""
echo "Next: copy the .ipa to Windows and open with Sideloadly"
echo "  (installer on this machine: ~/Documents/programs/sideloadly/SideloadlySetup64.exe)"
