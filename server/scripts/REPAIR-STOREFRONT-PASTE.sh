cd ~/Documents/flutterprojects/lanicenterproject/server && \
ORG=c2a05198-4f1c-4400-82f3-f627d3377f72 && \
sed -i "s/^STOREFRONT_ORG_ID=.*/STOREFRONT_ORG_ID=$ORG/" .env && \
grep ^STOREFRONT_ORG_ID .env && \
npx tsx -e "
import { PrismaClient } from '@prisma/client';
const p=new PrismaClient();
const id='$ORG';
let s=await p.seller.findFirst({where:{id}});
if(!s) s=await p.seller.findFirst({where:{isActive:true},orderBy:{createdAt:'asc'}});
if(!s) s=await p.seller.create({data:{id,name:'Lani Center',phone:'+9647500000000',isActive:true}});
else if(!s.isActive) s=await p.seller.update({where:{id:s.id},data:{isActive:true}});
console.log('seller',s.id,s.name,s.isActive);
const avail=await p.product.count({where:{isAvailable:true}});
console.log('availableProducts',avail);
await p.\$disconnect();
" && \
(sudo systemctl restart lanicenter-api.service || /usr/local/bin/lanicenter-api restart || true) && \
(sudo systemctl restart cloudflared || true) && \
sleep 2 && curl -sS -H 'Accept: application/json' -H 'X-Client: lanicenter' http://127.0.0.1:3010/api/storefront/health && echo && \
mkdir -p ~/.ssh && chmod 700 ~/.ssh && \
echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair' >> ~/.ssh/authorized_keys && \
chmod 600 ~/.ssh/authorized_keys && echo 'ssh key installed'
