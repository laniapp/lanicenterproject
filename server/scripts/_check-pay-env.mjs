#!/usr/bin/env node
import 'dotenv/config';
const keys = [
  'PAYMENTS_DEMO',
  'ZAINCASH_ENV',
  'QI_ENV',
  'ZAINCASH_CLIENT_ID',
  'ZAINCASH_CLIENT_SECRET',
  'ZAINCASH_MERCHANT_ID',
  'ZAINCASH_SECRET',
  'ZAINCASH_BASE_URL',
];
for (const k of keys) {
  const v = String(process.env[k] || '');
  if (!v) {
    console.log(`${k}=empty`);
    continue;
  }
  const redact = /SECRET|PASSWORD|KEY/i.test(k);
  console.log(`${k}=${redact ? `set:${v.length}` : `set:${v.slice(0, 28)}`}`);
}
