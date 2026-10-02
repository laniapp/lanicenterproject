#!/usr/bin/env node
import fs from 'fs';
const j = JSON.parse(fs.readFileSync('/tmp/p.json', 'utf8'));
const it = (j.items || [])[0] || {};
const keys = Object.keys(it).filter((k) => /cost|wholesale|source/i.test(k));
console.log(
  JSON.stringify(
    {
      name: it.nameEn || it.name,
      keys,
      vals: Object.fromEntries(keys.map((k) => [k, it[k]])),
      hasSourceCost: Object.prototype.hasOwnProperty.call(it, 'sourceCostIqd'),
      hasCostPrice: Object.prototype.hasOwnProperty.call(it, 'costPrice'),
    },
    null,
    2,
  ),
);
