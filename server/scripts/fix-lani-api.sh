#!/bin/bash
set -e
echo 80931967 | sudo -S bash -lc 'pkill -f "node dist/server.js" || true; sleep 2; systemctl reset-failed lanicenter-api.service; systemctl restart lanicenter-api.service'
sleep 7
systemctl is-active lanicenter-api.service
systemctl show -p MainPID,ActiveState,SubState --value lanicenter-api.service
pgrep -af 'node dist/server.js' | head -n 3
curl -sS -m 10 http://127.0.0.1:3010/api/health | head -c 160
echo
