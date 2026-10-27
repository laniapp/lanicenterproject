#!/usr/bin/env bash
# Install repo-local pre-commit that runs scripts/git-area-path-guard.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK_DIR="$ROOT/.git/hooks"
mkdir -p "$HOOK_DIR"
HOOK="$HOOK_DIR/pre-commit"

cat > "$HOOK" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
exec "$ROOT/scripts/git-area-path-guard.sh"
EOF
chmod +x "$HOOK"
chmod +x "$ROOT/scripts/git-area-path-guard.sh" "$ROOT/scripts/area-allowlist.sh"
echo "Installed $HOOK → scripts/git-area-path-guard.sh"
echo "Owner sessions (macOS user in LANI_OWNER_USERS, default rand) skip the guard."
echo "Workers: LANI_WORKER=1 and branch area/<name>."
