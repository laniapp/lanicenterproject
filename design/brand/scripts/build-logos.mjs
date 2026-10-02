#!/usr/bin/env node
/**
 * Lani Center product logo build.
 * All three products share Logo System v1 exact L geometry.
 * Only the tile fill differs: Customer Ocean, Supplier teal, Admin rose, POS indigo.
 */
import { writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', 'logos');

/**
 * White L geometry — keep full exact v1 scale (matches admin “perfect” home-screen size).
 * Do not shrink the glyph; unequal padding across apps came from adaptive-icon crop, not SVG scale.
 */
const GLYPH_SCALE = 1.0;
const ORIGIN_96 = 48;

function scaleGlyph96({ w, h, x, y, rx }) {
  return {
    w: w * GLYPH_SCALE,
    h: h * GLYPH_SCALE,
    x: ORIGIN_96 + (x - ORIGIN_96) * GLYPH_SCALE,
    y: ORIGIN_96 + (y - ORIGIN_96) * GLYPH_SCALE,
    rx: rx * GLYPH_SCALE,
  };
}

const exact96 = {
  stem: scaleGlyph96({ w: 14, h: 56, x: 20, y: 20, rx: 7 }),
  foot: scaleGlyph96({ w: 35, h: 14, x: 41, y: 62, rx: 7 }),
  dot: scaleGlyph96({ w: 13.3, h: 13.3, x: 42, y: 40.7, rx: 3.724 }),
};

/** Exact v1 mark geometry scaled from 96 → 64 viewBox. */
const CX = 64 / 96;
const exact = {
  tileRx: 21 * CX,
  stem: {
    w: exact96.stem.w * CX,
    h: exact96.stem.h * CX,
    x: exact96.stem.x * CX,
    y: exact96.stem.y * CX,
    rx: exact96.stem.rx * CX,
  },
  foot: {
    w: exact96.foot.w * CX,
    h: exact96.foot.h * CX,
    x: exact96.foot.x * CX,
    y: exact96.foot.y * CX,
    rx: exact96.foot.rx * CX,
  },
  dot: {
    w: exact96.dot.w * CX,
    h: exact96.dot.h * CX,
    x: exact96.dot.x * CX,
    y: exact96.dot.y * CX,
    rx: exact96.dot.rx * CX,
  },
};

const products = {
  customer: {
    label: 'Customer',
    aria: 'Lani Center',
    solidBg: '#2563EB',
    monoBg: '#121825',
    lockupLabel: 'MARKETPLACE',
    lockupColor: '#2563EB',
    lockupWidth: 248,
    chipLockup: true,
  },
  supplier: {
    label: 'Supplier',
    aria: 'Lani Center Supplier',
    solidBg: '#0F766E',
    monoBg: '#0F172A',
    lockupLabel: 'SUPPLIER',
    lockupColor: '#0F766E',
    lockupWidth: 300,
    chipLockup: true,
  },
  admin: {
    label: 'Admin',
    aria: 'Lani Center Admin',
    solidBg: '#E11D48',
    monoBg: '#0F172A',
    lockupLabel: 'ADMIN',
    lockupColor: '#E11D48',
    lockupWidth: 280,
    chipLockup: true,
  },
  pos: {
    label: 'POS',
    aria: 'Lani Center POS',
    solidBg: '#4F46E5',
    monoBg: '#0F172A',
    lockupLabel: 'POS',
    lockupColor: '#4F46E5',
    lockupWidth: 248,
    chipLockup: true,
  },
};

function exactGlyphs(fill = '#fff') {
  const { stem, foot, dot } = exact;
  return `  <rect width="${stem.w}" height="${stem.h}" x="${stem.x}" y="${stem.y}" fill="${fill}" rx="${stem.rx}"/>
  <rect width="${foot.w}" height="${foot.h}" x="${foot.x}" y="${foot.y}" fill="${fill}" rx="${foot.rx}"/>
  <rect width="${dot.w}" height="${dot.h}" x="${dot.x}" y="${dot.y}" fill="${fill}" rx="${dot.rx}"/>
`;
}

function tile(p, content) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" role="img" aria-label="${p.aria}">
  <title>Lani Center · ${p.label}</title>
  <rect width="64" height="64" rx="${exact.tileRx}" fill="${p.solidBg}"/>
${content}</svg>
`;
}

function monoTile(p, content, titleExtra = 'monochrome') {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" role="img" aria-label="${p.aria}">
  <title>Lani Center · ${p.label} ${titleExtra}</title>
  <rect width="64" height="64" rx="${exact.tileRx}" fill="${p.monoBg}"/>
${content}</svg>
`;
}

/** Full-bleed colored chip + white L + white title (buyer pattern for all roles). */
function lockupChip(p) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${p.lockupWidth} 64" role="img" aria-label="${p.aria}">
  <title>Lani Center · ${p.label} lockup</title>
  <rect width="${p.lockupWidth}" height="64" rx="${exact.tileRx}" fill="${p.solidBg}"/>
${exactGlyphs()}  <text x="72" y="42" font-family="Inter, system-ui, sans-serif" font-size="30" font-weight="800" fill="#FFFFFF" letter-spacing="-0.7">Lani Center</text>
</svg>
`;
}

/** Mark + title/subtitle on transparent/light background (on-dark uses light type). */
function lockupSplit(p, onDark = false) {
  const titleColor = onDark ? '#F8FAFC' : '#121825';
  const labelColor = onDark
    ? (p.label === 'Supplier'
        ? '#99F6E4'
        : p.label === 'Admin'
          ? '#FDA4AF'
          : p.label === 'POS'
            ? '#A5B4FC'
            : '#DBEAFE')
    : p.lockupColor;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${p.lockupWidth} 64" role="img" aria-label="${p.aria}">
  <title>Lani Center · ${p.label} lockup${onDark ? ' on dark' : ''}</title>
  <rect width="64" height="64" rx="${exact.tileRx}" fill="${p.solidBg}"/>
${exactGlyphs()}  <text x="84" y="30" font-family="Inter, system-ui, sans-serif" font-size="22" font-weight="800" fill="${titleColor}" letter-spacing="-0.5">Lani Center</text>
  <text x="84" y="50" font-family="Inter, system-ui, sans-serif" font-size="12" font-weight="700" fill="${labelColor}" letter-spacing="0.1em">${p.lockupLabel}</text>
</svg>
`;
}

/** Canonical 96×96 exact master — solid tile + padded white L. */
function exactMaster96(p) {
  const { stem, foot, dot } = exact96;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96" role="img" aria-label="${p.aria}">
  <rect width="96" height="96" fill="${p.solidBg}" rx="21"/>
  <rect width="${stem.w}" height="${stem.h}" x="${stem.x}" y="${stem.y}" fill="#fff" rx="${stem.rx}"/>
  <rect width="${foot.w}" height="${foot.h}" x="${foot.x}" y="${foot.y}" fill="#fff" rx="${foot.rx}"/>
  <rect width="${dot.w}" height="${dot.h}" x="${dot.x}" y="${dot.y}" fill="#fff" rx="${dot.rx}"/>
</svg>
`;
}

function write(rel, content) {
  const path = join(ROOT, rel);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
  return rel;
}

const written = [];

// Always rewrite all exact masters so glyph padding stays in sync.
written.push(write('customer/mark-v1-exact.svg', exactMaster96(products.customer)));
written.push(write('supplier/mark-v1-exact.svg', exactMaster96(products.supplier)));
written.push(write('admin/mark-v1-exact.svg', exactMaster96(products.admin)));
written.push(write('pos/mark-v1-exact.svg', exactMaster96(products.pos)));

for (const [key, p] of Object.entries(products)) {
  written.push(write(`${key}/mark.svg`, tile(p, exactGlyphs())));
  written.push(write(`${key}/mark-mono.svg`, monoTile(p, exactGlyphs())));
  written.push(write(`${key}/mark-micro.svg`, tile(p, exactGlyphs())));

  if (key === 'customer') {
    written.push(write(`${key}/lockup.svg`, lockupChip(p)));
    written.push(write(`${key}/lockup-on-dark.svg`, lockupChip(p)));
  } else {
    // Role lockups: colored chip lockup for headers + split on-dark variant.
    written.push(write(`${key}/lockup.svg`, lockupChip(p)));
    written.push(write(`${key}/lockup-on-dark.svg`, lockupSplit(p, true)));
  }
}

console.log(JSON.stringify({ written, exact, colors: {
  customer: products.customer.solidBg,
  supplier: products.supplier.solidBg,
  admin: products.admin.solidBg,
  pos: products.pos.solidBg,
} }, null, 2));
