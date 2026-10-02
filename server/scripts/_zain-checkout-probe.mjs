#!/usr/bin/env node
const Api = process.env.API_BASE || 'https://api.lanicenter.com';
const headers = {
  Accept: 'application/json',
  'Content-Type': 'application/json',
  'X-Client': 'lanicenter',
};

async function main() {
  const login = await fetch(`${Api}/api/storefront/auth/login`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      identifier: 'qa-buyer-smoke@lanicenter.local',
      password: 'QaSmoke99!',
    }),
  });
  const lj = await login.json();
  const token = lj.token || lj.accessToken;
  if (!token) throw new Error(`login failed: ${JSON.stringify(lj).slice(0, 200)}`);
  const auth = { ...headers, Authorization: `Bearer ${token}` };

  const prod = await (
    await fetch(`${Api}/api/storefront/products/7d173337-a69c-4a0d-ae95-934cb2224f39`, {
      headers: auth,
    })
  ).json();
  const vid = prod?.variants?.[0]?.id || prod?.variantId;
  const body = {
    items: [
      {
        productId: '7d173337-a69c-4a0d-ae95-934cb2224f39',
        variantId: vid,
        quantity: 1,
      },
    ],
    paymentMethod: 'ZAIN',
    customerName: 'QA Smoke',
    phone: '07501234567',
    governorate: 'Erbil',
    district: 'Downtown',
    landmark: 'Near citadel',
  };
  const res = await fetch(`${Api}/api/storefront/checkout`, {
    method: 'POST',
    headers: auth,
    body: JSON.stringify(body),
  });
  const text = await res.text();
  console.log(JSON.stringify({ status: res.status, body: text.slice(0, 500) }, null, 2));
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
