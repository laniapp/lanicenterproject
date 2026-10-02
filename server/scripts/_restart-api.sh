#!/bin/bash
set -e
echo 80931967 | sudo -S bash -c 'pkill -f "node dist/server.js" || true; sleep 2; systemctl reset-failed lanicenter-api.service; systemctl restart lanicenter-api.service'
sleep 6
systemctl is-active lanicenter-api.service
systemctl show -p MainPID --value lanicenter-api.service
curl -sS -m 10 http://127.0.0.1:3010/api/health | head -c 160
echo
