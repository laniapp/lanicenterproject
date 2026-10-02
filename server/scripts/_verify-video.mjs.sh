#!/usr/bin/env bash
set -euo pipefail
API="${1:-https://api.lanicenter.com}"
HDR=(-H 'Accept: application/json' -H 'X-Client: lanicenter')
curl -sS "${HDR[@]}" "$API/api/storefront/products?pageSize=1" -o /tmp/p.json
PID="$(node -pe 'require("/tmp/p.json").items[0].id')"
curl -sS "${HDR[@]}" "$API/api/storefront/products/$PID" -o /tmp/pdp.json
node <<'NODE'
const fs=require('fs');
const p=JSON.parse(fs.readFileSync('/tmp/pdp.json','utf8'));
const prod=p.product||p;
const vid=String(prod.videoUrl||'');
console.log(JSON.stringify({id:prod.id, videoUrl:vid, signed:/[?&]sig=/.test(vid)},null,2));
fs.writeFileSync('/tmp/vidurl.txt', vid);
NODE
VID="$(cat /tmp/vidurl.txt)"
echo "HEAD video"
curl -sSI "$VID" | head -12
# Try with range like a player
echo "GET range"
curl -sSI -H 'Range: bytes=0-1023' "$VID" | head -12
# Check file on disk from path
node <<'NODE'
const fs=require('fs');
const u=fs.readFileSync('/tmp/vidurl.txt','utf8').trim();
const m=u.match(/\/uploads\/[^?]+/);
console.log('path', m&&m[0]);
NODE
