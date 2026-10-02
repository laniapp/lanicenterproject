#!/usr/bin/env node
import fs from 'fs';
const j = JSON.parse(fs.readFileSync('/tmp/p.json', 'utf8'));
const it = (j.items || [])[0] || {};
console.log(
  JSON.stringify(
    {
      total: j.total,
      categoryId: it.categoryId,
      category: it.category,
      name: it.nameEn,
      image: Boolean(it.imageUrl || it.image),
      video: Boolean(it.videoUrl),
    },
    null,
    2,
  ),
);
