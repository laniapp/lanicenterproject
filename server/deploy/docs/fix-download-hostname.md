# Add / restore download.lanicenter.com on Cloudflare Tunnel
#
# Live approach (no Zero Trust API token / sudo on main token tunnel):
#   A dedicated locally-managed tunnel `lanicenter-download` owns the DNS CNAME.
#   Start it with:
#     bash server/deploy/scripts/run-download-tunnel.sh
#   Persist (user systemd):
#     systemctl --user enable --now lanicenter-download-tunnel.service
#
# Tunnel id: fe5ecb27-4df2-4bea-adf7-602218dbb88e
# DNS: download.lanicenter.com → fe5ecb27-….cfargotunnel.com
# Origin: http://127.0.0.1:3010
#
# Optional (dashboard on main "Lani Center" token tunnel instead):
#   Zero Trust → Networks → Tunnels → Lani Center → Public Hostname → Add:
#     Subdomain: download · Domain: lanicenter.com · Service: http://127.0.0.1:3010
#   Then you can stop the dedicated tunnel and point DNS back at the main tunnel.
#
# Public binary URLs are only advertised on download.lanicenter.com.
# supplier./admin. hosts redirect to download and keep version JSON for updaters only.
