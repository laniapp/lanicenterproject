#!/usr/bin/env bash
# Create a short demo product video and attach it to all available products.
# Run on the API host where public/uploads is served.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ORG="${ORG_ID:-c2a05198-4f1c-4400-82f3-f627d3377f72}"
DATA_ROOT="${LANI_DATA_ROOT:-$ROOT/public}"
VID_DIR="$DATA_ROOT/uploads/organizations/$ORG/videos"
mkdir -p "$VID_DIR"
OUT="$VID_DIR/lani-demo-product-$(date +%s).mp4"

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
