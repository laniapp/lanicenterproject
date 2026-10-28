#!/usr/bin/env bash
# Nightly Forgejo backup → /var/lib/lanicenter/backups/forgejo/
set -euo pipefail

DEST="${FORGEJO_DEST:-/opt/lanicenter/forgejo}"
OUT="${FORGEJO_BACKUP_DIR:-/var/lib/lanicenter/backups/forgejo}"
KEEP_DAYS="${FORGEJO_BACKUP_KEEP_DAYS:-14}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
WORKDIR="$OUT/$STAMP"

mkdir -p "$WORKDIR"
cd "$DEST"

docker compose exec -T db pg_dump -U forgejo forgejo | gzip -c >"$WORKDIR/forgejo.sql.gz"

# Repo data lives in named volume — copy via temporary container
VOL="$(docker volume ls -q --filter name=forgejo-data | head -1)"
if [[ -n "$VOL" ]]; then
  docker run --rm -v "$VOL:/data:ro" -v "$WORKDIR:/out" alpine:3.20 \
    tar czf /out/forgejo-data.tar.gz -C /data .
fi

# Prune old
find "$OUT" -mindepth 1 -maxdepth 1 -type d -mtime "+$KEEP_DAYS" -exec rm -rf {} +

echo "Backup OK: $WORKDIR"
ls -lh "$WORKDIR"
