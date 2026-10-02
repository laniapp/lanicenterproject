#!/usr/bin/env bash
# Re-seed demo dropship catalog with diverse ASIN pool (~50+ unique image buckets).
# Run ON Linux after syncing server/ from PC (includes build-diverse-asin-pool output).
set -euo pipefail

ROOT="${LANI_SERVER_ROOT:-$HOME/Documents/flutterprojects/lanicenterproject/server}"
cd "$ROOT"

echo "== diverse dropship re-seed @ $(pwd) =="

if [ ! -f scripts/data/asin-bulk-catalog.json ]; then
  echo "ERROR: missing scripts/data/asin-bulk-catalog.json — run build-diverse-asin-pool.mjs on PC first"
  exit 1
fi

node -e "const j=require('./scripts/data/asin-bulk-catalog.json'); const s=new Set((j.items||[]).map(i=>String(i.asin||'').toUpperCase()).filter(Boolean)); console.log('pool items', (j.items||[]).length, 'uniqueAsins', s.size); if(s.size<40){process.exit(2)}"

echo "== 1/7 wipe existing Lani Dropship catalog =="
APPLY=1 node scripts/wipe-lani-dropship-catalog.mjs

echo "== 2/7 reset seed checkpoint =="
rm -f tmp/seed-asin-bulk.checkpoint.json

echo "== 3/7 seed from diverse pool (TARGET=5000) =="
TARGET=5000 node scripts/seed-asin-bulk.mjs

echo "== 4/7 repair Amazon CDN stubs =="
APPLY=1 node scripts/repair-amazon-images.mjs || echo "WARN: repair-amazon-images"

echo "== 5/7 remirror + watermark =="
LIMIT=5000 FORCE=1 APPLY=1 node scripts/remirror-dropship-images.mjs || echo "WARN: remirror"

echo "== 6/7 localize ckb/ar =="
APPLY=1 node scripts/localize-demo-titles.mjs || echo "WARN: localize"

echo "== 7/7 attach demo videos + audit =="
APPLY=1 node scripts/attach-demo-product-videos.mjs 2>/dev/null || true
APPLY=1 node scripts/repair-unsigned-dropship-media.mjs 2>/dev/null || true
node scripts/_audit-upload-coverage.mjs || true
node scripts/_audit-catalog-quality.mjs || true

echo "== post-seed title sync from asin-titles.json =="
if [ -f scripts/asin-titles.json ]; then
  APPLY=1 node scripts/repair-dropship-titles-bulk.mjs || echo "WARN: bulk titles"
fi

echo "== 8/8 AliExpress/Alibaba marketplace mix (500 URLs, no Gemini required) =="
GEMINI_ENABLED=0 TARGET=500 node scripts/seed-real-marketplace-catalog.mjs || echo "WARN: marketplace mix"

echo "DONE diverse re-seed — verify uniqueImageAsins >= 40 from PC"
