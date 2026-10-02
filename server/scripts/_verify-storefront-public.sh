#!/usr/bin/env bash
set -euo pipefail
URL="${1:-https://api.lanicenter.com/api/storefront/products?pageSize=2}"
curl -sS -H 'Accept: application/json' -H 'X-Client: lanicenter' "$URL" \
  | node -e '
    let d=""; process.stdin.on("data",c=>d+=c); process.stdin.on("end",()=>{
      const j=JSON.parse(d);
      const it=(j.items||[])[0]||{};
      console.log(JSON.stringify({
        total:j.total,
        n:(j.items||[]).length,
        first:it.nameEn||it.name,
        image:Boolean(it.imageUrl||it.image),
        video:Boolean(it.videoUrl)
      },null,2));
    });
  '
