#!/usr/bin/env bash
set -euo pipefail
API="${1:-https://api.lanicenter.com}"
HDR=(-H 'Accept: application/json' -H 'X-Client: lanicenter')

echo "== discovery =="
curl -sS "${HDR[@]}" "$API/api/storefront/discovery" -o /tmp/disc.json
node -e '
const j=require("/tmp/disc.json");
const feat=j.featured||j.featuredProducts||[];
const items=Array.isArray(feat)?feat:(feat.items||[]);
console.log(JSON.stringify({
  keys:Object.keys(j).slice(0,20),
  featuredN: items.length,
  first: items[0]?{name:items[0].nameEn||items[0].name, image:!!(items[0].image||items[0].imageUrl), video:!!items[0].videoUrl}:null
},null,2));
'

echo "== product list =="
curl -sS "${HDR[@]}" "$API/api/storefront/products?pageSize=1" -o /tmp/p.json
PID="$(node -e 'const j=require("/tmp/p.json"); console.log((j.items||[])[0]?.id||"")')"
echo "id=$PID total=$(node -e 'console.log(require("/tmp/p.json").total)')"

echo "== PDP =="
curl -sS "${HDR[@]}" "$API/api/storefront/products/$PID" -o /tmp/pdp.json
node -e '
const p=require("/tmp/pdp.json");
const prod=p.product||p;
const img=prod.image||prod.imageUrl||"";
const keys=Object.keys(prod).filter(k=>/cost|sourceCost/i.test(k));
console.log(JSON.stringify({
  nameEn:prod.nameEn,
  nameCkb:prod.nameCkb,
  nameAr:prod.nameAr,
  image:img.slice(0,120),
  imagesN:(prod.images||[]).length,
  videoUrl:!!prod.videoUrl,
  variantsN:(prod.variants||[]).length,
  costKeys:keys,
  localUpload: String(img).includes("/uploads/"),
},null,2));
'
IMG="$(node -e 'const p=require("/tmp/pdp.json"); const prod=p.product||p; console.log(prod.image||prod.imageUrl||"")')"
if [[ -n "$IMG" ]]; then
  echo "== image GET =="
  curl -sSI "$IMG" | head -8
fi
if [[ -n "$(node -e 'const p=require("/tmp/pdp.json"); const prod=p.product||p; console.log(prod.videoUrl||"")')" ]]; then
  VID="$(node -e 'const p=require("/tmp/pdp.json"); const prod=p.product||p; console.log(prod.videoUrl||"")')"
  echo "== video HEAD =="
  curl -sSI "$VID" | head -8
fi
