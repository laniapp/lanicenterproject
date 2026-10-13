#!/usr/bin/env bash
# Publish / refresh desktop-version.json for buyer|supplier|admin|pos.
# Usage:
#   ./packaging/publish-desktop-manifest.sh buyer|supplier|admin|pos|all
# Reads version from the Flutter pubspec and points at domain-hosted installers.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FILTER="${1:-all}"

write_one() {
  local id="$1"
  local flutter_dir publish_dir windows_file linux_file
  case "$id" in
    buyer)
      flutter_dir=lanicenter
      publish_dir=server/public/site/releases
      windows_file=lanicenter-windows.exe
      linux_file=lanicenter-linux.deb
      ;;
    supplier)
      flutter_dir=lanicenter_supplier
      publish_dir=server/public/seller/releases
      windows_file=lanicenter-supplier-windows.exe
      linux_file=lanicenter-supplier-linux.deb
      ;;
    admin)
      flutter_dir=lanicenter_admin
      publish_dir=server/public/staff/releases
      windows_file=lanicenter-admin-windows.exe
      linux_file=lanicenter-admin-linux.deb
      ;;
    pos)
      flutter_dir=lanicenter_pos
      publish_dir=server/public/pos/releases
      windows_file=lanicenter-pos-windows.exe
      linux_file=lanicenter-pos-linux.deb
      ;;
    *) echo "Unknown app: $id" >&2; return 1 ;;
  esac

  local full ver_name dest force_json=false
  full="$(grep '^version:' "$ROOT/$flutter_dir/pubspec.yaml" | awk '{print $2}')"
  ver_name="${full%%+*}"
  dest="$ROOT/$publish_dir/desktop-version.json"
  mkdir -p "$ROOT/$publish_dir"

  # Prefer existing installer files; keep names even if missing (health still builds URLs).
  [[ -f "$ROOT/$publish_dir/$windows_file" ]] || echo "warn: missing $windows_file" >&2
  [[ -f "$ROOT/$publish_dir/$linux_file" ]] || echo "warn: missing $linux_file" >&2

  if [[ "${FORCE_UPDATE:-0}" == "1" || "${FORCE_UPDATE:-}" == "true" ]]; then
    force_json=true
  fi

  cat >"$dest" <<EOF
{
  "version": "${full}",
  "versionName": "${ver_name}",
  "windowsFile": "${windows_file}",
  "linuxFile": "${linux_file}",
  "forceUpdate": ${force_json},
  "publishedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF
  chmod 644 "$dest"
  echo "Wrote $dest ($(python3 -c "import json;print(json.load(open('$dest'))['version'])"))"
}

case "$FILTER" in
  all) for a in buyer supplier admin pos; do write_one "$a"; done ;;
  buyer|supplier|admin|pos) write_one "$FILTER" ;;
  *) echo "Usage: $0 [buyer|supplier|admin|pos|all]"; exit 1 ;;
esac
