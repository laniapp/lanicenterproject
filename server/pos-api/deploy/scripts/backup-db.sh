#!/usr/bin/env bash
# PostgreSQL dump for Node.js host (no Docker).
# Example cron: 0 3 * * * /path/to/server/deploy/scripts/backup-db.sh

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="$ROOT/deploy/.env"
BACKUP_DIR="$ROOT/backups"
mkdir -p "$BACKUP_DIR"

if [ -f "$ENV_FILE" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
fi

USER_NAME="${POSTGRES_USER:-lani_pos}"
DB_NAME="${POSTGRES_DB:-lani_center_pos}"
HOST="${POSTGRES_HOST:-127.0.0.1}"
PORT_DB="${POSTGRES_PORT:-5432}"
export PGPASSWORD="${POSTGRES_PASSWORD:-}"

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
FILE="$BACKUP_DIR/lani_pg_${STAMP}.sql"

if ! command -v pg_dump >/dev/null 2>&1; then
  echo "ERROR: pg_dump not found. Install postgresql-client."
  exit 1
fi

pg_dump -h "$HOST" -p "$PORT_DB" -U "$USER_NAME" -d "$DB_NAME" -F p -f "$FILE"
echo "Backup written: $FILE"
