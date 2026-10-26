#!/usr/bin/env bash
# Injected at Cursor session start for worker Mac accounts (copy to ~/.cursor/hooks/).
set -euo pipefail
cat >/dev/null || true
AREA="${LANI_AREA:-unset}"
cat <<EOF
{"additional_context":"LANI WORKER MODE. You may only work on Lani Center. Claimed area: ${AREA}. Read docs/AREA_WORKERS.md and docs/WORKER_ACCOUNT_LOCKDOWN.md. Stay on branch area/${AREA} (or a short topic off it). Edit only that area paths. Do not open other repos, touch secrets, force-push main, or redeploy production unless roster assigns area/server. Prefer flutter run on the booted iOS Simulator for buyer UI."}
EOF
