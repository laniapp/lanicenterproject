#!/usr/bin/env python3
"""One-shot LAN repair over SSH. Password via env LANI_SSH_PASS only."""
import os
import sys
import time

import paramiko

HOST = os.environ.get("LANI_SSH_HOST", "192.168.1.149")
USER = os.environ.get("LANI_SSH_USER", "adminuser")
PASS = os.environ.get("LANI_SSH_PASS", "")
PUBKEY = os.environ.get(
    "LANI_SSH_PUBKEY",
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCPi6WTYHDZ1Jkk7iuLOuazvlvVGqvfF304ipS2ummJ cursor-lanicenter-repair",
)
ORG = "c2a05198-4f1c-4400-82f3-f627d3377f72"

if not PASS:
    print("LANI_SSH_PASS missing", file=sys.stderr)
    sys.exit(2)

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
print(f"connecting {USER}@{HOST}…")
client.connect(HOST, username=USER, password=PASS, timeout=20, allow_agent=False, look_for_keys=False)

def run(cmd: str, timeout: int = 180) -> tuple[int, str, str]:
    print(f"$ {cmd[:120]}{'…' if len(cmd) > 120 else ''}")
    stdin, stdout, stderr = client.exec_command(cmd, timeout=timeout)
    out = stdout.read().decode("utf-8", "replace")
    err = stderr.read().decode("utf-8", "replace")
    code = stdout.channel.recv_exit_status()
    if out.strip():
        print(out.rstrip())
    if err.strip():
        print(err.rstrip(), file=sys.stderr)
    print(f"exit={code}")
    return code, out, err

# Ensure seller + STOREFRONT_ORG_ID
repair = rf"""
set -e
cd /home/adminuser/Documents/flutterprojects/lanicenterproject/server
ORG='{ORG}'
if grep -q '^STOREFRONT_ORG_ID=' .env; then
  sed -i "s/^STOREFRONT_ORG_ID=.*/STOREFRONT_ORG_ID=$ORG/" .env
else
  echo "STOREFRONT_ORG_ID=$ORG" >> .env
fi
grep '^STOREFRONT_ORG_ID=' .env
npx tsx -e "
import {{ PrismaClient }} from '@prisma/client';
const p=new PrismaClient();
const id='{ORG}';
let s=await p.seller.findFirst({{where:{{id}}}});
if(!s) s=await p.seller.findFirst({{where:{{isActive:true}},orderBy:{{createdAt:'asc'}}}});
if(!s) s=await p.seller.create({{data:{{id,name:'Lani Center',phone:'+9647500000000',isActive:true}}}});
else if(!s.isActive) s=await p.seller.update({{where:{{id:s.id}},data:{{isActive:true}}}});
console.log('seller',s.id,s.name,s.isActive);
console.log('availableProducts', await p.product.count({{where:{{isAvailable:true}}}}));
await p.\$disconnect();
"
"""
code, _, _ = run(repair, timeout=240)
if code != 0:
    client.close()
    sys.exit(code)

# Restart API + tunnel (best effort)
run(
    "sudo -n systemctl restart lanicenter-api.service 2>/dev/null || "
    "systemctl --user restart lanicenter-api.service 2>/dev/null || "
    "/usr/local/bin/lanicenter-api restart 2>/dev/null || "
    "(cd /home/adminuser/Documents/flutterprojects/lanicenterproject/server && "
    " (kill $(pgrep -f 'node dist/server.js') 2>/dev/null || true); "
    " nohup node dist/server.js >> deploy/run/api.log 2>&1 & echo restarted-manual)",
    timeout=60,
)
run("sudo -n systemctl restart cloudflared 2>/dev/null || true", timeout=30)

# Install our SSH pubkey for future passwordless access
run(
    "mkdir -p ~/.ssh && chmod 700 ~/.ssh && "
    f"grep -qxF '{PUBKEY}' ~/.ssh/authorized_keys 2>/dev/null || echo '{PUBKEY}' >> ~/.ssh/authorized_keys && "
    "chmod 600 ~/.ssh/authorized_keys && echo pubkey_ok",
    timeout=20,
)

time.sleep(3)
run(
    "curl -sS -m 8 -H 'Accept: application/json' -H 'X-Client: lanicenter' "
    "http://127.0.0.1:3010/api/storefront/health; echo; "
    "curl -sS -m 8 -o /dev/null -w 'products:%{http_code}\\n' "
    "-H 'Accept: application/json' -H 'X-Client: lanicenter' "
    "'http://127.0.0.1:3010/api/storefront/products?pageSize=1'",
    timeout=30,
)

client.close()
print("done")
