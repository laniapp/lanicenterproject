#!/usr/bin/env bash
# OWASP ZAP baseline against Lani public hosts (run on homeserver with Docker).
# Usage: ./zap-baseline.sh [out_dir]
set -euo pipefail

OUT="${1:-/tmp/lani-zap-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"
IMAGE="${ZAP_IMAGE:-ghcr.io/zaproxy/zaproxy:stable}"

TARGETS=(
  "https://api.lanicenter.com/"
  "https://lanicenter.com/"
  "https://www.lanicenter.com/"
  "https://sellers.lanicenter.com/"
  "https://staff.lanicenter.com/"
  "https://download.lanicenter.com/"
)

echo "ZAP image: $IMAGE"
echo "Reports → $OUT"

docker pull "$IMAGE"

fail=0
for url in "${TARGETS[@]}"; do
  name=$(echo "$url" | sed -E 's#https?://##; s#[/:]#-#g; s#-$##')
  echo "=== baseline $url ==="
  # -I: do not fail the container on WARN; we grade exit ourselves after.
  if ! docker run --rm -v "$OUT:/zap/wrk:rw" "$IMAGE" zap-baseline.py \
    -t "$url" \
    -m 5 \
    -d \
    -J "zap-${name}.json" \
    -r "zap-${name}.html" \
    -w "zap-${name}.md" \
    -I; then
    echo "WARN: zap-baseline exited non-zero for $url (see report)"
    fail=1
  fi
done

echo "Done. Open $OUT/zap-*.html"
exit "$fail"
