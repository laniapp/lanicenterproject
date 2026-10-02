#!/usr/bin/env node
/**
 * Diagnose storefront product image URLs and HTTP reachability.
 */
const API = process.env.API || 'https://api.lanicenter.com';

async function head(url) {
  try {
    const r = await fetch(url, { method: 'HEAD', redirect: 'follow' });
    return { status: r.status, type: r.headers.get('content-type'), len: r.headers.get('content-length') };
  } catch (e) {
    return { error: String(e.message || e) };
  }
}

async function get(url) {
  try {
    const r = await fetch(url, { method: 'GET', redirect: 'follow', headers: { Range: 'bytes=0-64' } });
    const buf = Buffer.from(await r.arrayBuffer());
    return {
      status: r.status,
      type: r.headers.get('content-type'),
      bytes: buf.length,
      magic: buf.slice(0, 4).toString('hex'),
    };
  } catch (e) {
    return { error: String(e.message || e) };
  }
}

const res = await fetch(`${API}/api/storefront/products?pageSize=5`, {
  headers: { Accept: 'application/json', 'X-Client': 'lanicenter' },
});
const j = await res.json();
console.log('products HTTP', res.status, 'total', j.total);
const items = j.items || [];
for (const it of items.slice(0, 5)) {
  const img = it.image || it.imageUrl || '';
  const images = Array.isArray(it.images) ? it.images : [];
  console.log('\n---', it.nameEn || it.name);
  console.log('image:', img);
  console.log('images[0]:', images[0] || null);
  if (img) {
    console.log('HEAD', await head(img));
    console.log('GET ', await get(img));
  }
}

const stock = items.find((x) => String(x.image || '').includes('/uploads/'));
if (!stock) {
  // probe a known local upload from discovery if any
  const d = await fetch(`${API}/api/storefront/discovery`, {
    headers: { Accept: 'application/json', 'X-Client': 'lanicenter' },
  });
  const dj = await d.json();
  const feat = (dj.featured || dj.items || []).find((x) => String(x.image || x.imageUrl || '').includes('/uploads/'));
  if (feat) {
    const u = feat.image || feat.imageUrl;
    console.log('\n--- upload sample', feat.nameEn || feat.name);
    console.log('image:', u);
    console.log('HEAD', await head(u));
    console.log('GET ', await get(u));
  }
}
