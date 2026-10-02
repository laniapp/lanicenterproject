#!/usr/bin/env bash
# Run ON the Linux server (RDP or after SSH) — catalog title + localize + remirror audit.
# Does not require PC Tailscale SSH if you paste this in a Linux terminal.
set -euo pipefail

ROOT="${LANI_SERVER_ROOT:-$HOME/Documents/flutterprojects/lanicenterproject/server}"
cd "$ROOT"

echo "== catalog repair @ $(pwd) =="

if [ ! -f scripts/asin-titles.json ]; then
  echo "WARN: scripts/asin-titles.json missing — run fetch-asin-titles.ps1 on PC first and sync server/"
fi

echo "== 1/5 bulk titles from asin-titles.json (image ASIN) =="
if [ -f scripts/asin-titles.json ]; then
  APPLY=1 node scripts/repair-dropship-titles-bulk.mjs || echo "WARN: repair-dropship-titles-bulk failed"
else
  echo "== 1/5 fix titles from sourceUrl ASIN (fallback) =="
  APPLY=1 node scripts/fix-dropship-titles-from-asin.mjs || echo "WARN: fix-dropship-titles-from-asin failed"
fi

echo "== 2/5 localize demo titles (ckb/ar) =="
APPLY=1 node scripts/localize-demo-titles.mjs || echo "WARN: localize-demo-titles failed"

echo "== 3/5 remirror images from sourceUrl ASIN (FORCE, cap 5000) =="
LIMIT=5000 FORCE=1 APPLY=1 node scripts/remirror-dropship-images.mjs || echo "WARN: remirror failed"

echo "== 4/5 audit upload coverage =="
node scripts/_audit-upload-coverage.mjs || true
node scripts/_audit-catalog-quality.mjs || true

echo "DONE catalog repair"
