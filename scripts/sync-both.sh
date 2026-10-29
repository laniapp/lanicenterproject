#!/usr/bin/env bash
# Compare Mac/Linux local tips to Forgejo (origin) and GitHub (github-backup).
# Fast-forward idle local branches that are strict ancestors. Never resets a dirty tree.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "sync-both: not a git repo: $ROOT" >&2
  exit 1
fi

dirty="$(git status --porcelain)"
if [[ -n "$dirty" ]]; then
  echo "sync-both: working tree is dirty — stop and show it. Do not reset --hard."
  git status -sb
  exit 2
fi

echo "=== fetch ==="
git fetch origin --prune
if git remote get-url github-backup >/dev/null 2>&1; then
  git fetch github-backup --prune || echo "sync-both: github-backup fetch failed (cold copy optional)"
else
  echo "sync-both: no github-backup remote"
fi

BRANCHES=(main area/buyer area/design area/server area/admin area/supplier area/pos area/support)
current="$(git branch --show-current || true)"
fail=0

echo "=== tips (local / origin / github-backup) ==="
printf '%-16s %-10s %-10s %-10s %s\n' BRANCH LOCAL ORIGIN GITHUB NOTE
for b in "${BRANCHES[@]}"; do
  loc="$(git rev-parse --short "$b" 2>/dev/null || echo MISSING)"
  ori="$(git rev-parse --short "origin/$b" 2>/dev/null || echo MISSING)"
  if git rev-parse --verify "github-backup/$b" >/dev/null 2>&1; then
    gh="$(git rev-parse --short "github-backup/$b")"
  else
    gh=MISSING
  fi
  note=OK
  if [[ "$ori" == MISSING ]]; then
    note=NO_ORIGIN
    fail=1
  elif [[ "$loc" != MISSING && "$loc" != "$ori" ]]; then
    if git merge-base --is-ancestor "$b" "origin/$b" 2>/dev/null; then
      if [[ "$b" == "$current" ]]; then
        note=BEHIND_CURRENT
        fail=1
      else
        git branch -f "$b" "origin/$b"
        loc="$(git rev-parse --short "$b")"
        note=FF
      fi
    else
      note=DIVERGED
      fail=1
    fi
  fi
  if [[ "$gh" != MISSING && "$ori" != MISSING && "$gh" != "$ori" ]]; then
    note="${note}+GH_DRIFT"
    fail=1
  fi
  printf '%-16s %-10s %-10s %-10s %s\n' "$b" "$loc" "$ori" "$gh" "$note"
done

if [[ -n "$current" ]]; then
  echo "=== current branch: $current ==="
  if git rev-parse --verify "origin/$current" >/dev/null 2>&1; then
    if git merge-base --is-ancestor HEAD "origin/$current" && \
       [[ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$current")" ]]; then
      echo "fast-forwarding current branch from origin/$current"
      git pull --ff-only origin "$current"
    elif [[ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$current")" ]]; then
      echo "current branch is not a fast-forward of origin/$current — stop"
      fail=1
    fi
  fi
fi

echo "=== SESSION_BRIEF ==="
brief_ref=""
if [[ -n "${current:-}" ]] && git cat-file -e "${current}:docs/agent/SESSION_BRIEF.md" 2>/dev/null; then
  brief_ref="$current"
elif git cat-file -e HEAD:docs/agent/SESSION_BRIEF.md 2>/dev/null; then
  brief_ref=HEAD
elif git cat-file -e origin/main:docs/agent/SESSION_BRIEF.md 2>/dev/null; then
  brief_ref=origin/main
fi
if [[ -n "$brief_ref" ]]; then
  echo "(from $brief_ref)"
  git show "$brief_ref:docs/agent/SESSION_BRIEF.md" | head -40
else
  echo "(SESSION_BRIEF missing)"
fi

if [[ "$fail" -ne 0 ]]; then
  echo "sync-both: DRIFT — fix before editing" >&2
  exit 1
fi
echo "sync-both: OK"
exit 0
