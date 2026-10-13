#!/usr/bin/env node
/**
 * E6 API-level live sync smoke (no Flutter UI).
 *
 * Simulates two POS clients against a local pos-api:
 *   Client A — login, register device, push a completed cash sale (+ item + stock movement)
 *   Client B — login, register peer device, pull since 0, assert sale entities appear
 *
 * Usage:
 *   BASE_URL=http://127.0.0.1:3000 node scripts/e6-sync-smoke.mjs
 *   # If BASE_URL is unset, probes :3000 then :3002 for lanicenter-pos-api /health
 *   # (main marketplace API often occupies :3000 on agent hosts).
 *
 * Exit 0 on PASS; non-zero on FAIL. Writes JSON summary to stdout and optional OUT_FILE.
 */

import { randomUUID } from 'crypto';
import { writeFileSync } from 'fs';

let BASE = (process.env.BASE_URL || '').replace(/\/$/, '');
const USER = process.env.POS_USER || 'admin1';
const PASS = process.env.POS_PASS || 'admin1';
const OUT = process.env.OUT_FILE || '';

async function req(method, path, { token, body, base } = {}) {
  const root = (base || BASE).replace(/\/$/, '');
  const headers = { Accept: 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${root}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = { raw: text };
  }
  if (!res.ok) {
    const err = new Error(`${method} ${path} → ${res.status}: ${text.slice(0, 400)}`);
    err.status = res.status;
    err.body = json;
    throw err;
  }
  return json;
}

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

/** Prefer explicit BASE_URL; otherwise pick the first host serving lanicenter-pos-api. */
async function resolvePosApiBase() {
  if (BASE) return BASE;
  const candidates = ['http://127.0.0.1:3000', 'http://127.0.0.1:3002'];
  const errors = [];
  for (const candidate of candidates) {
    try {
      const health = await req('GET', '/health', { base: candidate });
      if (health?.status === 'ok' && health?.db === true) {
        if (
          health.service &&
          health.service !== 'lanicenter-pos-api'
        ) {
          errors.push(`${candidate}: service=${health.service}`);
          continue;
        }
        return candidate;
      }
      errors.push(`${candidate}: health not ok`);
    } catch (err) {
      errors.push(`${candidate}: ${err.message}`);
    }
  }
  throw new Error(
    `no lanicenter-pos-api on ${candidates.join(' or ')} (${errors.join('; ')}). Set BASE_URL.`,
  );
}

async function main() {
  BASE = await resolvePosApiBase();
  const started = new Date().toISOString();
  const invoiceId = `e6-sale-${randomUUID()}`;
  const itemId = `e6-item-${randomUUID()}`;
  const moveId = `e6-move-${randomUUID()}`;
  const productId = `e6-prod-${randomUUID()}`;
  const deviceA = `e6-device-a-${randomUUID().slice(0, 8)}`;
  const deviceB = `e6-device-b-${randomUUID().slice(0, 8)}`;

  const health = await req('GET', '/health');
  assert(health.status === 'ok' && health.db === true, 'health not ok');
  if (health.service) {
    assert(
      health.service === 'lanicenter-pos-api',
      `expected lanicenter-pos-api, got ${health.service}`,
    );
  }

  const loginA = await req('POST', '/auth/login', {
    body: { username: USER, password: PASS },
  });
  assert(loginA.accessToken, 'login A missing accessToken');
  const tokenA = loginA.accessToken;

  const loginB = await req('POST', '/auth/login', {
    body: { username: USER, password: PASS },
  });
  const tokenB = loginB.accessToken;

  await req('POST', '/devices/register', {
    token: tokenA,
    body: {
      id: deviceA,
      name: 'E6 Phone (smoke)',
      platform: 'linux',
      appVersion: 'e6-smoke',
      label: 'Phone',
      pendingOutbox: 3,
      syncCursor: 0,
    },
  });
  await req('POST', '/devices/register', {
    token: tokenB,
    body: {
      id: deviceB,
      name: 'E6 PC (smoke)',
      platform: 'linux',
      appVersion: 'e6-smoke',
      label: 'PC',
      pendingOutbox: 0,
      syncCursor: 0,
    },
  });

  const now = new Date().toISOString();
  const push = await req('POST', '/sync/push', {
    token: tokenA,
    body: {
      changes: [
        {
          entityType: 'products',
          entityId: productId,
          operation: 'upsert',
          deviceId: deviceA,
          rowVersion: 1,
          updatedAt: now,
          payload: {
            id: productId,
            barcode: `E6-SMOKE-${productId.replace(/[^a-zA-Z0-9]/g, '').slice(-12)}`,
            name: 'E6 Smoke Product',
            stock: 8,
            price: 1000,
            currentWac: 500,
          },
        },
        {
          entityType: 'sale_invoices',
          entityId: invoiceId,
          operation: 'upsert',
          deviceId: deviceA,
          rowVersion: 1,
          updatedAt: now,
          payload: {
            id: invoiceId,
            customerId: '',
            customerName: 'Walk-in',
            paymentMethod: 'cash',
            totalAmount: 2000,
            discount: 0,
            amountPaid: 2000,
            changeDue: 0,
            date: now,
            userId: loginA.user?.id || 'admin-seed-0001',
            status: 'normal',
            accountantNotes: '',
          },
        },
        {
          entityType: 'sale_invoice_items',
          entityId: itemId,
          operation: 'upsert',
          deviceId: deviceA,
          rowVersion: 1,
          updatedAt: now,
          payload: {
            id: itemId,
            invoiceId,
            productId,
            productName: 'E6 Smoke Product',
            quantity: 2,
            purchasePrice: 500,
            salePrice: 1000,
            wacAtSale: 500,
          },
        },
        {
          entityType: 'stock_movements',
          entityId: moveId,
          operation: 'upsert',
          deviceId: deviceA,
          rowVersion: 1,
          updatedAt: now,
          payload: {
            id: moveId,
            productId,
            locationId: 'loc_main_store',
            qty: -2,
            type: 'sale',
            refType: 'sale_invoice',
            refId: invoiceId,
            userId: loginA.user?.id || 'admin-seed-0001',
            createdAt: now,
            unitCost: 500,
          },
        },
      ],
    },
  });

  assert(Array.isArray(push.acked), 'push missing acked');
  assert(
    push.acked.includes(`sale_invoices:${invoiceId}`),
    `sale_invoices not acked: ${JSON.stringify(push)}`,
  );
  assert(
    push.acked.includes(`sale_invoice_items:${itemId}`),
    `sale_invoice_items not acked: ${JSON.stringify(push)}`,
  );
  assert(
    push.acked.includes(`stock_movements:${moveId}`),
    `stock_movements not acked: ${JSON.stringify(push)}`,
  );
  assert(!push.rejected?.length, `push rejected: ${JSON.stringify(push.rejected)}`);

  const pull = await req('GET', '/sync/pull?since=0&limit=2000', { token: tokenB });
  const types = new Set(
    (pull.changes || [])
      .filter((c) =>
        [invoiceId, itemId, moveId, productId].includes(c.entityId),
      )
      .map((c) => c.entityType),
  );
  assert(types.has('sale_invoices'), 'peer pull missing sale_invoices');
  assert(types.has('sale_invoice_items'), 'peer pull missing sale_invoice_items');
  assert(types.has('stock_movements'), 'peer pull missing stock_movements');

  const snap = await req(
    'GET',
    `/sync/snapshot?entities=sale_invoices,sale_invoice_items,stock_movements`,
    { token: tokenB },
  );
  const sales = snap.data?.sale_invoices || [];
  assert(
    sales.some((r) => String(r.id) === invoiceId),
    'snapshot missing pushed sale_invoice',
  );

  const summary = {
    result: 'PASS',
    proofLevel:
      'API dual-client push/pull (not physical two-device Flutter UI). Cloud /api/pos needs Accept/X-Client/JSON Content-Type (proxy gate).',
    baseUrl: BASE,
    started,
    finished: new Date().toISOString(),
    deviceA,
    deviceB,
    invoiceId,
    pushAcked: push.acked,
    pullCursor: pull.nextCursor,
    pullMatchedTypes: [...types].sort(),
    snapshotSaleCount: sales.length,
    supplierGoal: 'QUEUED — not implemented',
  };

  console.log(JSON.stringify(summary, null, 2));
  if (OUT) {
    writeFileSync(OUT, JSON.stringify(summary, null, 2) + '\n');
  }
}

main().catch((err) => {
  const fail = {
    result: 'FAIL',
    error: err.message,
    baseUrl: BASE,
    supplierGoal: 'QUEUED — not implemented',
  };
  console.error(JSON.stringify(fail, null, 2));
  if (OUT) {
    try {
      writeFileSync(OUT, JSON.stringify(fail, null, 2) + '\n');
    } catch {
      /* ignore */
    }
  }
  process.exit(1);
});
