#!/usr/bin/env bash
# Remove retired pos-api.lanicenter.com from local tunnel reference config.
set -euo pipefail

CFG="${HOME}/.cloudflared/config.yml"
if [ -f "$CFG" ] && grep -q 'pos-api.lanicenter.com' "$CFG"; then
  cp -a "$CFG" "${CFG}.bak.$(date +%Y%m%d%H%M%S)"
  sed -i '/hostname: pos-api\.lanicenter\.com/,+1d' "$CFG"
  echo "✓ Removed pos-api.lanicenter.com from $CFG"
else
  echo "✓ No pos-api hostname in $CFG"
fi

echo
echo "Production tunnel uses /etc/cloudflared/token — remove pos-api there too:"
echo "  Cloudflare Zero Trust → Networks → Tunnels → Public Hostname → delete pos-api.lanicenter.com"
echo "POS URL: https://api.lanicenter.com/api/pos"
