#!/bin/bash
# Start Forgejo only after its Tailscale bind address exists.
# A boot that binds 3042 too early leaves the app container with no network.
set -euo pipefail
cd /opt/lanicenter/forgejo

ip="$(awk -F= '/^FORGEJO_BIND_IP=/{print $2}' .env)"
ip="${ip:-100.109.172.92}"

for _ in $(seq 1 45); do
  if ip -4 addr show | grep -q "inet ${ip}/"; then
    docker compose up -d db
    docker compose up -d --force-recreate --no-deps forgejo
    exit 0
  fi
  sleep 2
done

echo "Forgejo bind address ${ip} is not on this host" >&2
exit 1
