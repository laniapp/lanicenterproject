#!/usr/bin/env bash
# Create a short demo product video and attach it to all available dropship products.
set -euo pipefail
ROOT="/home/adminuser/Documents/flutterprojects/lanicenterproject/server"
ORG="c2a05198-4f1c-4400-82f3-f627d3377f72"
VID_DIR="$ROOT/public/uploads/organizations/$ORG/videos"
mkdir -p "$VID_DIR"
OUT="$VID_DIR/lani-demo-product-$(date +%s).mp4"

# 6s Ocean-branded motion clip (no external assets)
ffmpeg -y -f lavfi -i "color=c=0x2563EB:s=720x720:d=6" \
  -f lavfi -i "sine=frequency=440:duration=6" \
  -vf "drawtext=text='Lani Center':fontsize=48:fontcolor=white:x=(w-text_w)/2:y=(h-text_h)/2" \
  -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest -movflags +faststart \
  "$OUT" 2>/tmp/ffmpeg-demo.log

REL="/uploads/organizations/$ORG/videos/$(basename "$OUT")"
echo "created $REL ($(stat -c%s "$OUT") bytes)"

cd "$ROOT"
APPLY=1 REL="$REL" node <<'NODE'
import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient();
const rel = process.env.REL;
const r = await prisma.product.updateMany({
  where: { isAvailable: true },
  data: { videoUrl: rel },
});
console.log(JSON.stringify({ updated: r.count, videoUrl: rel }, null, 2));
await prisma.$disconnect();
NODE
