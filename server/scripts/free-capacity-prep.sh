#!/usr/bin/env bash
# Free capacity prep before running the API as a server on this PC.
set -euo pipefail

echo "== Free capacity prep =="

# Stop leftover Flutter/Android build daemons (often 8–10GB+ RAM).
if pgrep -f 'GradleDaemon' >/dev/null 2>&1; then
  pkill -f 'GradleDaemon' || true
  echo "Stopped GradleDaemon process(es)."
else
  echo "No GradleDaemon running."
fi

# Optional: stop Kotlin daemons from Android builds.
if pgrep -f 'kotlin-daemon' >/dev/null 2>&1; then
  pkill -f 'kotlin-daemon' || true
  echo "Stopped kotlin-daemon process(es)."
else
  echo "No kotlin-daemon running."
fi

free -h | head -2
echo
echo "Next:"
echo "  cd server && npm run build && npm run start:pm2"
echo "  Put Cloudflare (orange cloud) in front of the domain for free CDN."
echo "  Docs: server/docs/free-capacity.md"
