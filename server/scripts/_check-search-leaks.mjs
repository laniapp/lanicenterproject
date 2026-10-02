#!/usr/bin/env node
const q = process.argv[2] || 'phone';
const res = await fetch(
  `https://api.lanicenter.com/api/storefront/products?q=${encodeURIComponent(q)}&limit=24`,
  { headers: { Accept: 'application/json', 'X-Client': 'lanicenter' } },
);
const j = await res.json();
const leakRe = /shoe|sneaker|bag|sandal|boot|backpack|handbag/i;
const leaks = (j.items || []).filter((i) => leakRe.test(i.nameEn || ''));
console.log(
  JSON.stringify(
    {
      q,
      total: j.total,
      count: (j.items || []).length,
      uniqueTitles: [...new Set((j.items || []).map((i) => (i.nameEn || '').split(' - ')[0]))].slice(0, 12),
      leaks: leaks.map((i) => ({ id: i.id, name: i.nameEn, category: i.category, store: i.sourceStore })),
    },
    null,
    2,
  ),
);
