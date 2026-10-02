#!/usr/bin/env bash
# Apply Lani Center white-label branding inside the running Support stack.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "Updating installation config (Lani Center)…"
docker compose exec -T rails bundle exec rails runner "
cfg = InstallationConfig.find_or_initialize_by(name: 'INSTALLATION_NAME')
cfg.value = ENV.fetch('INSTALLATION_NAME', 'Lani Center')
cfg.save!
%w[BRAND_NAME BRAND_URL WIDGET_BRAND_URL LOGO LOGO_DARK LOGO_THUMBNAIL TERMS_URL PRIVACY_URL].each do |key|
  next if ENV[key].to_s.strip.empty?
  c = InstallationConfig.find_or_initialize_by(name: key)
  c.value = ENV[key]
  c.save!
end
puts 'branding saved'
" || {
  echo "Rails runner branding failed — try after first boot:"
  echo "  docker compose exec rails bundle exec rails branding:update"
  exit 1
}

echo "Done. Open http://127.0.0.1:3020 — UI should say Lani Center, not Chatwoot."
