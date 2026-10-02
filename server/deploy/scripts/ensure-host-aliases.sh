#!/usr/bin/env bash
# Keep HOST_* CSV aligned with tunnel/DNS (_HOST_ALIASES_DNS.txt).
# Canonical seller host must be supplier.lanicenter.com (sellers.* is retired).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${LANI_ENV_FILE:-$ROOT/.env}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ensure-host-aliases: skip (no $ENV_FILE)"
  exit 0
fi

fix_csv_key() {
  local key="$1"
  local canonical="$2"
  shift 2
  local -a aliases=("$@")
  local line current
  line="$(grep -E "^${key}=" "$ENV_FILE" || true)"
  [[ -n "$line" ]] || return 0

  current="${line#${key}=}"
  current="${current//\"/}"

  # Already canonical-only or canonical-first with no retired hosts first.
  if [[ "$current" == "$canonical" ]] || [[ "$current" == "${canonical},"* ]]; then
    return 0
  fi

  local rebuilt="$canonical"
  local part
  IFS=',' read -ra parts <<< "$current"
  for part in "${parts[@]}"; do
    part="$(echo "$part" | tr '[:upper:]' '[:lower:]' | xargs)"
    [[ -z "$part" || "$part" == "$canonical" ]] && continue
    for alias in "${aliases[@]}"; do
      if [[ "$part" == "$alias" ]]; then
        rebuilt+=",$alias"
        break
      fi
    done
  done

  if [[ "$rebuilt" != "$current" ]]; then
    sed -i "s|^${key}=.*|${key}=${rebuilt}|" "$ENV_FILE"
    echo "ensure-host-aliases: ${key}=${rebuilt} (was ${current})"
  fi
}

fix_csv_key HOST_DOWNLOAD download.lanicenter.com
fix_csv_key HOST_SELLERS supplier.lanicenter.com sellers.lanicenter.com seller.lanicenter.com
fix_csv_key HOST_STAFF admin.lanicenter.com staff.lanicenter.com
fix_csv_key HOST_MOBILE m.lanicenter.com
