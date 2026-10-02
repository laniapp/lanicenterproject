#!/usr/bin/env bash
# Local OpenAI-compatible proxy for Lani AI (translate, search expand, dropship).
# Default free backend: Yqcloud via g4f on :1337
set -euo pipefail
PORT="${G4F_PORT:-1337}"
KEY="${G4F_API_KEY:-g4f}"
PROVIDER="${GEMINI_PROVIDER:-Yqcloud}"
MODEL="${GEMINI_MODEL:-gemini-flash-lite}"

if ss -ltn 2>/dev/null | grep -q ":${PORT} "; then
  echo "g4f already listening on :${PORT}"
  exit 0
fi

exec python3 -m g4f \
  --port "$PORT" \
  --no-gui \
  --g4f-api-key "$KEY" \
  --provider "$PROVIDER" \
  --model "$MODEL"
