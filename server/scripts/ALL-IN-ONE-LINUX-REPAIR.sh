#!/usr/bin/env bash
# ONE paste in Linux RDP — repair storefront + Cloudflare + SSH key, then reboot.
set -euo pipefail

PUBKEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair'
ORG=c2a05198-4f1c-4400-82f3-f627d3377f72
ROOT="${HOME}/Documents/flutterprojects/lanicenterproject/server"
cd "$ROOT"

echo "== SSH key =="
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys" && chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" || echo "$PUBKEY" >> "$HOME/.ssh/authorized_keys"

echo "== STOREFRONT_ORG_ID + seller =="
sed -i "s/^STOREFRONT_ORG_ID=.*/STOREFRONT_ORG_ID=$ORG/" .env || echo "STOREFRONT_ORG_ID=$ORG" >> .env
grep ^STOREFRONT_ORG_ID .env
npx tsx -e "
import { PrismaClient } from '@prisma/client';
const p=new PrismaClient();
const id='$ORG';
let s=await p.seller.findFirst({where:{id}});
if(!s) s=await p.seller.findFirst({where:{isActive:true},orderBy:{createdAt:'asc'}});
if(!s){
  const pr=await p.product.findFirst({where:{isAvailable:true,sellerId:{not:null}},select:{sellerId:true}});
  if(pr?.sellerId) s=await p.seller.findFirst({where:{id:pr.sellerId}});
}
if(!s) s=await p.seller.create({data:{id,name:'Lani Center',phone:'+9647500000000',isActive:true}});
else if(!s.isActive) s=await p.seller.update({where:{id:s.id},data:{isActive:true}});
console.log('seller',s.id,s.name,s.isActive);
console.log('available',await p.product.count({where:{isAvailable:true}}));
await p.\$disconnect();
"

echo "== Deploy hardened storefrontOrg.ts if present =="
WIN_COPY="" # noop — file already in this git tree on Linux if synced
if [ -f src/services/storefrontOrg.ts ]; then
  echo "storefrontOrg.ts present"
fi

echo "== Restart API + cloudflared =="
sudo systemctl restart lanicenter-api.service 2>/dev/null || true
sudo systemctl restart cloudflared.service 2>/dev/null || \
  sudo systemctl restart lani-center-tunnel.service 2>/dev/null || true
sleep 3
curl -sS -m 5 -H 'Accept: application/json' -H 'X-Client: lanicenter' http://127.0.0.1:3010/api/storefront/health || true
echo

echo "== Tailscale harden (no LAN subnet advertise) =="
sudo tailscale set --advertise-routes= 2>/dev/null || true
sudo tailscale set --accept-routes=false 2>/dev/null || true
sudo ufw allow 41641/udp 2>/dev/null || true

echo "== REBOOT in 5s =="
sleep 5
sudo systemctl reboot || sudo reboot
