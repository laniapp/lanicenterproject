#!/usr/bin/env bash
# Repair storefront when API is up but storefrontReady=false (no active Seller).
# Run ON the API host: bash scripts/repair-storefront-org.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
ORG_ID="${STOREFRONT_ORG_ID:-c2a05198-4f1c-4400-82f3-f627d3377f72}"

node --input-type=module <<'NODE'
import { PrismaClient } from '@prisma/client';
import fs from 'fs';
import path from 'path';

const prisma = new PrismaClient();
const preferred = process.env.ORG_ID || 'c2a05198-4f1c-4400-82f3-f627d3377f72';

try {
  let seller = await prisma.seller.findFirst({ where: { id: preferred } });
  if (!seller) {
    seller = await prisma.seller.findFirst({
      where: {
        OR: [
          { name: { equals: 'Lani Center', mode: 'insensitive' } },
          { name: { contains: 'Lani', mode: 'insensitive' } },
        ],
      },
      orderBy: { createdAt: 'asc' },
    });
  }
  if (!seller) {
    seller = await prisma.seller.findFirst({ orderBy: { createdAt: 'asc' } });
  }
  if (!seller) {
    seller = await prisma.seller.create({
      data: {
        id: preferred,
        name: 'Lani Center',
        phone: '+9647500000000',
        isActive: true,
      },
    });
    console.log('created seller', seller.id);
  } else if (!seller.isActive) {
    seller = await prisma.seller.update({
      where: { id: seller.id },
      data: { isActive: true },
    });
    console.log('reactivated seller', seller.id);
  } else {
    console.log('seller ok', seller.id, seller.name);
  }

  // Do NOT mass-reassign products owned by other sellers.
  const nullSeller = await prisma.product.updateMany({
    where: { isAvailable: true, sellerId: null },
    data: { sellerId: seller.id },
  });
  console.log('reattached null-seller products', nullSeller.count);

  const envPath = path.join(process.cwd(), '.env');
  let env = fs.readFileSync(envPath, 'utf8');
  if (/^STOREFRONT_ORG_ID=.*/m.test(env)) {
    env = env.replace(/^STOREFRONT_ORG_ID=.*/m, `STOREFRONT_ORG_ID=${seller.id}`);
  } else {
    env += `\nSTOREFRONT_ORG_ID=${seller.id}\n`;
  }
  fs.writeFileSync(envPath, env);
  console.log('wrote STOREFRONT_ORG_ID=' + seller.id);

  const avail = await prisma.product.count({ where: { isAvailable: true } });
  console.log(JSON.stringify({ sellerId: seller.id, availableProducts: avail }, null, 2));
} finally {
  await prisma.$disconnect();
}
NODE

# Prefer non-interactive restart
if command -v /usr/local/bin/lanicenter-api >/dev/null 2>&1; then
  /usr/local/bin/lanicenter-api restart 2>/dev/null || true
fi
if systemctl --user is-active lanicenter-api.service >/dev/null 2>&1; then
  systemctl --user restart lanicenter-api.service || true
elif systemctl is-active lanicenter-api.service >/dev/null 2>&1; then
  systemctl restart lanicenter-api.service 2>/dev/null || true
fi

# Restart cloudflare tunnel if present
if systemctl is-active cloudflared >/dev/null 2>&1; then
  systemctl restart cloudflared 2>/dev/null || true
fi

sleep 2
curl -sS -m 5 -H 'Accept: application/json' -H 'X-Client: lanicenter' \
  'http://127.0.0.1:3010/api/storefront/health' || true
echo
