#!/usr/bin/env bash
# Pull latest project code on the Linux server, rebuild API, restart, then clean junk.
#
# Safe: never deletes .env, secrets/, /var/lib/lanicenter, Postgres, or cloudflared.
#
# Usage (on lanicenter host):
#   sudo bash scripts/server-auto-update.sh
#   sudo bash scripts/server-auto-update.sh --ref main
#   sudo bash scripts/server-auto-update.sh --clean-only
#   sudo bash scripts/server-auto-update.sh --no-restart
#
# Env:
#   LANI_UPDATE_REF   git branch/tag (default: cursor/rename-sana-to-lani-f9e2)
#   LANI_PROJECT_ROOT absolute path to lanicenterproject (auto-detected)
#   LANI_GIT_REMOTE   remote name (default: origin)

set -euo pipefail

REF="${LANI_UPDATE_REF:-cursor/rename-sana-to-lani-f9e2}"
REMOTE_NAME="${LANI_GIT_REMOTE:-origin}"
DO_UPDATE=1
DO_BUILD=1
DO_RESTART=1
DO_CLEAN=1
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --ref)
      REF="${2:?--ref needs a value}"
      shift 2
      ;;
    --ref=*)
      REF="${1#--ref=}"
      shift
      ;;
    --clean-only)
      DO_UPDATE=0
      DO_BUILD=0
      DO_RESTART=0
      DO_CLEAN=1
      shift
      ;;
    --no-restart)
      DO_RESTART=0
      shift
      ;;
    --no-clean)
      DO_CLEAN=0
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '2,18p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

log() { printf '==> %s\n' "$*"; }
run() {
  if [ "$DRY_RUN" = "1" ]; then
    printf '[dry-run] %s\n' "$*"
    return 0
  fi
  # shellcheck disable=SC2294
  eval "$@"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${LANI_PROJECT_ROOT:-}"
if [ -z "$ROOT" ]; then
  if [ -d "$SCRIPT_DIR/../server" ]; then
    ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
  elif [ -d /home/adminuser/Documents/flutterprojects/lanicenterproject/server ]; then
    ROOT=/home/adminuser/Documents/flutterprojects/lanicenterproject
  elif [ -d /opt/lanicenter/server ]; then
    ROOT=/opt/lanicenter
  else
    echo "ERROR: cannot find lanicenterproject root. Set LANI_PROJECT_ROOT=..."
    exit 1
  fi
fi

cd "$ROOT"
log "Project root: $ROOT"
log "Ref: $REF"

if [ "$DO_UPDATE" = "1" ]; then
  if [ ! -d .git ]; then
    echo "ERROR: $ROOT is not a git repo. Init/clone first."
    exit 1
  fi

  if ! git remote get-url "$REMOTE_NAME" >/dev/null 2>&1; then
    echo "ERROR: git remote '$REMOTE_NAME' missing."
    echo "  git remote add origin https://github.com/lanicenter/lanicenterproject.git"
    echo "  Then authenticate: gh auth login && gh auth setup-git"
    exit 1
  fi

  if command -v gh >/dev/null 2>&1; then
    gh auth setup-git >/dev/null 2>&1 || true
  fi

  log "Fetching $REMOTE_NAME"
  run "git fetch --prune '$REMOTE_NAME'"

  TARGET=""
  if git rev-parse --verify "$REMOTE_NAME/$REF" >/dev/null 2>&1; then
    TARGET="$REMOTE_NAME/$REF"
  elif git rev-parse --verify "refs/tags/$REF" >/dev/null 2>&1; then
    TARGET="$REF"
  else
    echo "ERROR: ref '$REF' not found on remote '$REMOTE_NAME'"
    exit 1
  fi

  log "Hard reset to $TARGET (tracked files only; .env/secrets stay if untracked)"
  run "git checkout -B '$REF' '$TARGET'"
  run "git reset --hard '$TARGET'"
  run "git clean -fd -e server/.env -e .env -e secrets -e secrets/ -e paths.env -e '*.pem' -e '*.key'"
fi

if [ "$DO_BUILD" = "1" ]; then
  log "Build server"
  run "cd '$ROOT/server' && npm ci --omit=optional"
  run "cd '$ROOT/server' && npm install --include=optional sharp || true"
  run "cd '$ROOT/server' && npm run build"
fi

if [ "$DO_RESTART" = "1" ]; then
  log "Restart lanicenter-api"
  if [ "$(id -u)" -eq 0 ]; then
    run "systemctl restart lanicenter-api.service || systemctl restart lani-center-api.service"
    run "systemctl is-active lanicenter-api.service || systemctl is-active lani-center-api.service || true"
  else
    run "sudo systemctl restart lanicenter-api.service || sudo systemctl restart lani-center-api.service"
  fi
fi

if [ "$DO_CLEAN" = "1" ]; then
  CLEAN="$ROOT/server/deploy/scripts/linux-host-optimize.sh"
  if [ -f "$CLEAN" ]; then
    log "Optimize / clean junk"
    run "bash '$CLEAN'"
  else
    log "Running legacy linux-clean.sh"
    run "bash '$ROOT/server/deploy/scripts/linux-clean.sh'"
  fi
fi

log "Done."
