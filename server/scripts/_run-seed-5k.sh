#!/bin/bash
set -e
cd /home/adminuser/Documents/flutterprojects/lanicenterproject/server
mkdir -p tmp
pkill -f seed-marketplace-via-explore.mjs 2>/dev/null || true
sleep 1
nohup env TARGET=5000 RESUME=1 DELAY_MS=2500 node scripts/seed-marketplace-via-explore.mjs >> tmp/seed-explore-5k.log 2>&1 &
echo PID=$!
sleep 2
pgrep -af seed-marketplace-via-explore.mjs || true
tail -n 10 tmp/seed-explore-5k.log || true