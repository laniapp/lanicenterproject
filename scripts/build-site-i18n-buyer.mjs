/**
 * Build server/public/site/js/i18n-buyer.js from native buyer web i18n (ESM → browser IIFE).
 * Usage: node scripts/build-site-i18n-buyer.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { bundles, RTL, t, isRtl } from '../native/packages/l10n/buyer/web/i18n.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const out = path.join(root, 'server/public/site/js/i18n-buyer.js');

const body =
  `/** Auto-generated from native/packages/l10n/buyer/web/i18n.js — do not edit.\n` +
  ` * Rebuild: node scripts/build-site-i18n-buyer.mjs\n` +
  ` * (or: node native/tools/sync-l10n.mjs && node scripts/build-site-i18n-buyer.mjs)\n` +
  ` */\n` +
  `(function (global) {\n` +
  `  "use strict";\n` +
  `  var RTL = ${JSON.stringify([...RTL])};\n` +
  `  var bundles = ${JSON.stringify(bundles)};\n` +
  `  function t(lang, key, vars) {\n` +
  `    vars = vars || {};\n` +
  `    var b = bundles[lang] || bundles.en || {};\n` +
  `    var s = b[key];\n` +
  `    if (s == null && bundles.en) s = bundles.en[key];\n` +
  `    if (s == null) s = key;\n` +
  `    s = String(s);\n` +
  `    for (var k in vars) {\n` +
  `      if (Object.prototype.hasOwnProperty.call(vars, k)) {\n` +
  `        s = s.split("{" + k + "}").join(String(vars[k]));\n` +
  `      }\n` +
  `    }\n` +
  `    return s;\n` +
  `  }\n` +
  `  function isRtl(lang) { return RTL.indexOf(lang) !== -1; }\n` +
  `  global.LaniI18n = { RTL: RTL, bundles: bundles, t: t, isRtl: isRtl };\n` +
  `})(typeof window !== "undefined" ? window : globalThis);\n`;

fs.writeFileSync(out, body);
console.log('wrote', out, '(' + Math.round(body.length / 1024) + ' KB)');

// sanity: verify helper exports used so bundlers don't tree-shake conceptually
void t;
void isRtl;
