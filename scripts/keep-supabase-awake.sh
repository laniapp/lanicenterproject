#!/usr/bin/env bash
# Free Supabase projects pause after a week with no database traffic.
# Run this once a day from any computer that is on. GitHub could not store
# the scheduled copy because this login cannot update workflow files.
set -euo pipefail
curl -fsS \
  -H "apikey: sb_publishable_HLB2te5v42JepLtWj55yxQ_D694Vx9y" \
  -H "Authorization: Bearer sb_publishable_HLB2te5v42JepLtWj55yxQ_D694Vx9y" \
  "https://znccrvkitfjlupwtalqz.supabase.co/rest/v1/app_remote_config?select=key&limit=1"
echo
