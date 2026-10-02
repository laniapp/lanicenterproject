#!/bin/bash
set -e
cd /home/adminuser/Documents/flutterprojects/lanicenterproject/server
mkdir -p tmp scripts/data
pkill -f seed-marketplace-via-explore.mjs 2>/dev/null || true
pkill -f seed-asin-bulk.mjs 2>/dev/null || true
sleep 1
nohup env TARGET=5000 RESUME=0 node scripts/seed-asin-bulk.mjs >> tmp/seed-asin-bulk.log 2>&1 &
echo PID=$!
sleep 3
tail -n 20 tmp/seed-asin-bulk.log || true