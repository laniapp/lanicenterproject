/**
 * Product color catalog + per-product colorOptions helpers.
 * Slugs are stable keys used in attributeOptions.Color / variant attributes.
 */

export type ColorOptionRow = {
  slug: string;
  nameEn: string;
  nameCkb: string;
  nameAr: string;
  hex: string;
  imageUrl?: string | null;
};

const MAX_COLORS = 12;

export const slugifyColor = (raw: string): string => {
  const s = String(raw || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48);
  return s || `custom-${Date.now().toString(36)}`;
};

export const normalizeHex = (raw: unknown): string => {
  let h = String(raw || '').trim();
  if (!h) return '#6B7280';
  if (!h.startsWith('#')) h = `#${h}`;
  if (/^#[0-9a-fA-F]{3}$/.test(h)) {
    const r = h[1];
    const g = h[2];
    const b = h[3];
    h = `#${r}${r}${g}${g}${b}${b}`;
  }
  if (!/^#[0-9a-fA-F]{6}$/.test(h)) return '#6B7280';
  return h.toUpperCase();
};

/** Normalize product colorOptions payload; empty / invalid rows skipped. Max 12. */
export const normalizeColorOptions = (raw: unknown): ColorOptionRow[] => {
  const list = Array.isArray(raw) ? raw : [];
  const out: ColorOptionRow[] = [];
  const seen = new Set<string>();
  for (const row of list) {
    if (!row || typeof row !== 'object') continue;
    const r = row as Record<string, unknown>;
    const nameEn = String(r.nameEn || r.name || r.label || '').trim();
    const nameCkb = String(r.nameCkb || nameEn).trim() || nameEn;
    const nameAr = String(r.nameAr || nameEn).trim() || nameEn;
    if (!nameEn && !nameCkb && !nameAr) continue;
    let slug = String(r.slug || '').trim().toLowerCase();
    if (!slug) slug = slugifyColor(nameEn || nameCkb || nameAr);
    if (seen.has(slug)) continue;
    seen.add(slug);
    const hex = normalizeHex(r.hex || r.swatch || r.color);
    const imageUrlRaw = r.imageUrl ?? r.image;
    const imageUrl =
      imageUrlRaw == null || imageUrlRaw === ''
        ? null
        : String(imageUrlRaw).trim() || null;
    out.push({
      slug,
      nameEn: nameEn || nameCkb || nameAr,
      nameCkb: nameCkb || nameEn || nameAr,
      nameAr: nameAr || nameEn || nameCkb,
      hex,
      ...(imageUrl ? { imageUrl } : {})
    });
    if (out.length >= MAX_COLORS) break;
  }
  return out;
};

/** Legacy comma colors string from colorOptions (English names). */
export const legacyColorsFromOptions = (rows: ColorOptionRow[]): string | null => {
  if (!rows.length) return null;
  return rows.map((r) => r.nameEn || r.slug).join(', ');
};

/** Merge colorOptions into attributeOptions.Color (slugs). */
export const applyColorOptionsToAttributeOptions = (
  attrOpts: Record<string, string[]>,
  colorOptions: ColorOptionRow[]
): Record<string, string[]> => {
  const next = { ...attrOpts };
  if (colorOptions.length) {
    next.Color = colorOptions.map((c) => c.slug);
  } else {
    delete next.Color;
  }
  return next;
};

/** Map Color slug → optional image for variant inheritance. */
export const colorImageBySlug = (
  colorOptions: ColorOptionRow[]
): Record<string, string> => {
  const map: Record<string, string> = {};
  for (const c of colorOptions) {
    if (c.imageUrl) map[c.slug] = c.imageUrl;
  }
  return map;
};

/** Backfill colorOptions from legacy colors string when JSON empty. */
export const colorOptionsFromLegacyString = (
  colors: string | null | undefined,
  catalogBySlugOrName?: Map<string, ColorOptionRow>
): ColorOptionRow[] => {
  const parts = String(colors || '')
    .split(/[,|;/]/)
    .map((s) => s.trim())
    .filter(Boolean);
  if (!parts.length) return [];
  const out: ColorOptionRow[] = [];
  const seen = new Set<string>();
  for (const part of parts) {
    const key = part.toLowerCase();
    const slug = slugifyColor(part);
    const fromCat =
      catalogBySlugOrName?.get(slug) ||
      catalogBySlugOrName?.get(key) ||
      catalogBySlugOrName?.get(part);
    const row: ColorOptionRow = fromCat
      ? { ...fromCat, imageUrl: undefined }
      : {
          slug,
          nameEn: part,
          nameCkb: part,
          nameAr: part,
          hex: '#6B7280'
        };
    if (seen.has(row.slug)) continue;
    seen.add(row.slug);
    out.push(row);
    if (out.length >= MAX_COLORS) break;
  }
  return out;
};
