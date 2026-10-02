#!/usr/bin/env bash
# Paste into Linux RDP terminal (adminuser). Fixes Tailscale + SSH from Windows.
set -euo pipefail

PUBKEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair'

echo "== 1) Install / update Tailscale =="
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi
sudo systemctl enable --now tailscaled

echo "== 2) Bring Tailscale up (SSH + MagicDNS; NO LAN subnet routes — those make peers hairpin WAN and feel dead-slow) =="
# Clear any approved 192.168.1.0/24 advertisement. Same-LAN clients should use 192.168.1.149 directly.
sudo tailscale up --ssh --accept-dns --accept-routes=false --advertise-exit-node=false --advertise-routes= --operator="$(whoami)" || true
sudo tailscale set --ssh=true 2>/dev/null || true
sudo tailscale set --operator="$(whoami)" 2>/dev/null || true
sudo tailscale set --advertise-exit-node=false 2>/dev/null || true
sudo tailscale set --advertise-routes= 2>/dev/null || true
sudo tailscale set --accept-routes=false 2>/dev/null || true
sudo tailscale set --accept-dns=true 2>/dev/null || true

echo "== 2b) Allow Tailscale UDP on LAN (helps direct peer, not FRA relay) =="
if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow 41641/udp || true
fi
sudo systemctl restart tailscaled
sleep 2
sudo tailscale up --ssh --accept-dns --accept-routes=false --advertise-exit-node=false --advertise-routes= --operator="$(whoami)" || true

echo "== 3) Status =="
tailscale status || true
tailscale ip -4 || true
if ! tailscale status >/dev/null 2>&1; then
  echo "NOT LOGGED IN — open this URL, then re-run this script:"
  sudo tailscale up --ssh --accept-dns --operator="$(whoami)" || true
  exit 1
fi

echo "== 4) Open SSH on Tailscale (ufw / firewalld / nft) =="
# Tailscale CGNAT range
if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow in on tailscale0 to any port 22 proto tcp || true
  sudo ufw allow from 100.64.0.0/10 to any port 22 proto tcp || true
  sudo ufw status verbose || true
fi
if command -v firewall-cmd >/dev/null 2>&1; then
  sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="100.64.0.0/10" port port="22" protocol="tcp" accept' || true
  sudo firewall-cmd --reload || true
fi

echo "== 5) Ensure sshd is up and listening =="
sudo systemctl enable --now ssh 2>/dev/null || sudo systemctl enable --now sshd 2>/dev/null || true
sudo systemctl restart ssh 2>/dev/null || sudo systemctl restart sshd 2>/dev/null || true
ss -ltn | grep ':22' || true

echo "== 6) Install Windows Cursor SSH key =="
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys"
chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" || echo "$PUBKEY" >> "$HOME/.ssh/authorized_keys"
echo "authorized_keys ready"

echo "== 7) Quick checks =="
echo "Tailscale IP: $(tailscale ip -4)"
echo "MagicDNS: lanicenter"
echo "From Windows try:"
echo "  ssh -i %USERPROFILE%\\.ssh\\id_ed25519_lanicenter adminuser@100.109.172.92"
echo "  curl http://100.109.172.92:3010/api/health"
echo "DONE"
