#!/usr/bin/env bash
# Start Lani Center Support (Chatwoot CE, white-labeled).
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f .env ]]; then
  echo "Missing .env"
  exit 1
fi

docker compose pull
docker compose up -d
echo "Preparing database…"
docker compose run --rm rails bundle exec rails db:chatwoot_prepare
bash scripts/apply-branding.sh || true
echo
echo "Support dashboard: http://127.0.0.1:3020"
echo "Create the first agent account in the browser, then add a Website inbox."
echo "See ../server/docs/live-support.md"
