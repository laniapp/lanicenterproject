/**
 * Smoke-test AI search against local/production API.
 * Usage: npx tsx scripts/search-smoke.ts [baseUrl]
 */
const BASE = (process.argv[2] || 'http://127.0.0.1:3010').replace(/\/$/, '');

type Case = { q: string; expect: 'hit' | 'empty'; note?: string };

const cases: Case[] = [
  { q: 'sofa', expect: 'hit' },
  { q: 'كنبة', expect: 'hit' },
  { q: 'سۆفا', expect: 'hit' },
  { q: 'قورئان', expect: 'hit', note: 'real catalog category' },
  { q: 'xyznotaproduct999', expect: 'empty' },
  { q: 'a', expect: 'empty' } // too short → 400 treated as pass if status 400
];

async function run() {
  let fail = 0;
  for (const c of cases) {
    const res = await fetch(`${BASE}/api/storefront/ai-search`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Host: 'api.lanicenter.com'
      },
      body: JSON.stringify({ q: c.q })
    });
    const body: any = await res.json().catch(() => ({}));
    if (c.q.length < 2) {
      const ok = res.status === 400;
      console.log(ok ? 'OK' : 'FAIL', c.q, res.status, body.errorKey || body.mode);
      if (!ok) fail += 1;
      continue;
    }
    const n = Array.isArray(body.productIds) ? body.productIds.length : -1;
    const mode = String(body.mode || '');
    const ok =
      c.expect === 'empty'
        ? n === 0 || mode === 'empty'
        : n > 0 && mode !== 'empty';
    console.log(ok ? 'OK' : 'FAIL', JSON.stringify(c.q), { n, mode, tookMs: body.tookMs });
    if (!ok) fail += 1;
  }
  process.exit(fail ? 1 : 0);
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
