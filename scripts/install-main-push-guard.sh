#!/usr/bin/env bash
# Free substitute for GitHub Pro branch protection: local pre-push guard.
# Blocks force-push to main and discourages direct (non-merge) pushes to main.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$ROOT/.git/hooks/pre-push"
mkdir -p "$ROOT/.git/hooks"

cat > "$HOOK" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# stdin lines: <local_ref> <local_sha> <remote_ref> <remote_sha>
while read -r local_ref local_sha remote_ref remote_sha; do
  [[ "$remote_ref" == "refs/heads/main" || "$remote_ref" == "refs/heads/master" ]] || continue
  if [[ "${LANI_ALLOW_DIRECT_MAIN:-0}" == "1" ]]; then
    continue
  fi
  # Deny force / non-fast-forward indicators (zero remote sha rewrite)
  if [[ "$remote_sha" =~ ^0+$ ]]; then
    echo "main-guard: refusing to create/replace main from this push. Open a PR instead." >&2
    echo "Override once: LANI_ALLOW_DIRECT_MAIN=1 git push ..." >&2
    exit 1
  fi
  # If local tip is not a merge commit and not already on origin/main ancestry via PR habit,
  # require merge commit (2 parents) for tip going to main.
  parents=$(git rev-list --parents -n 1 "$local_sha" | awk '{print NF-1}')
  if [[ "$parents" -lt 2 ]]; then
    # Allow if this is only updating to an already-pushed merge (no new commits) — still warn
    echo "main-guard: tip $local_sha is not a merge commit." >&2
    echo "Prefer: PR area/* → main, then pull. Override: LANI_ALLOW_DIRECT_MAIN=1" >&2
    exit 1
  fi
done
exit 0
EOF
chmod +x "$HOOK"
echo "Installed $HOOK (free main push guard)."
echo "Override: LANI_ALLOW_DIRECT_MAIN=1 git push origin main"
