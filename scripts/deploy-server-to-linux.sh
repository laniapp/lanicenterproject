#!/usr/bin/env bash
# Deploy server from PC → Linux. Git Bash / WSL friendly.
#
# Usage:
#   ./scripts/deploy-server-to-linux.sh
#   ./scripts/deploy-server-to-linux.sh --with-releases

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REMOTE="${LANI_LINUX_HOST:-adminuser@100.109.172.92}"
KEY="${LANI_SSH_KEY:-$HOME/.ssh/id_ed25519_lanicenter}"
REMOTE_ROOT="${LANI_REMOTE_ROOT:-/opt/lanicenter}"
WITH_RELEASES=0
SKIP_RESTART=0

for arg in "$@"; do
  case "$arg" in
    --with-releases) WITH_RELEASES=1 ;;
    --skip-restart) SKIP_RESTART=1 ;;
  esac
done

STAGE="$ROOT/_deploy_stage"
TAR="$STAGE/server-deploy.tgz"
mkdir -p "$STAGE"

echo "==> Deploy server → $REMOTE"
(
  cd "$ROOT/server"
  tar czf "$TAR" \
    --exclude=node_modules \
    --exclude=dist \
    --exclude=.env \
    --exclude=deploy/mail \
    --exclude=deploy/run \
    --exclude=public/site/releases \
    --exclude=public/seller/releases \
    --exclude=public/staff/releases \
    --exclude=public/uploads \
    .
)

scp -i "$KEY" -o IdentitiesOnly=yes "$TAR" "$REMOTE:/tmp/server-deploy.tgz"

ssh -i "$KEY" -o IdentitiesOnly=yes "$REMOTE" \
  "WITH_RELEASES=$WITH_RELEASES SKIP_RESTART=$SKIP_RESTART REMOTE_ROOT=$REMOTE_ROOT bash -s" <<'REMOTE'
set -euo pipefail
cd "$REMOTE_ROOT/server"
tar xzf /tmp/server-deploy.tgz
rm -f /tmp/server-deploy.tgz
npm ci --omit=optional
npm install --include=optional sharp
npm run build
npx prisma migrate deploy
bash deploy/scripts/linux-clean.sh
if [ "$SKIP_RESTART" != "1" ]; then
  sudo systemctl restart lani-center-api 2>/dev/null || sudo systemctl restart lanicenter-api 2>/dev/null || true
fi
REMOTE

if [ "$WITH_RELEASES" = "1" ]; then
  for surface in site seller staff; do
    local="$ROOT/server/public/$surface/releases"
    [ -d "$local" ] || continue
    ssh -i "$KEY" -o IdentitiesOnly=yes "$REMOTE" "mkdir -p /var/lib/lanicenter/releases/$surface"
    scp -i "$KEY" -o IdentitiesOnly=yes "$local"/* "$REMOTE:/var/lib/lanicenter/releases/$surface/" 2>/dev/null || true
  done
fi

echo "Done."
