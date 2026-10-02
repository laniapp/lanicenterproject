#!/usr/bin/env bash
set -euo pipefail
API="${1:-https://api.lanicenter.com}"
curl -sS -H 'Accept: application/json' -H 'X-Client: lanicenter' \
  "$API/api/storefront/products?pageSize=2" -o /tmp/p.json
node <<'NODE'
const fs = require('fs');
const j = JSON.parse(fs.readFileSync('/tmp/p.json', 'utf8'));
const it = (j.items || [])[0] || {};
console.log(JSON.stringify({
  total: j.total,
  nameEn: it.nameEn,
  nameCkb: it.nameCkb,
  nameAr: it.nameAr,
  image: it.image || it.imageUrl,
  video: Boolean(it.videoUrl),
  hasCost: 'sourceCostIqd' in it || 'costPrice' in it,
}, null, 2));
fs.writeFileSync('/tmp/imgurl.txt', String(it.image || it.imageUrl || ''));
NODE
IMG="$(cat /tmp/imgurl.txt)"
echo "GET $IMG"
curl -sSI "$IMG" | head -12
