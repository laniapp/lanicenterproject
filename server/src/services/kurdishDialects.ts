/**
 * Kurdish dialect taxonomy for AI chat + search aliasing.
 * UI locales: en | ar | ckb | kmr | bad | hac
 * Micro-accents map to nearest UI locale; Gemini uses this for normalize/reply.
 */
import { readFileSync } from 'fs';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';

export type UiLocale = 'en' | 'ar' | 'ckb' | 'kmr' | 'bad' | 'hac';

export type DialectFamilyId =
  | 'kurmanji'
  | 'sorani'
  | 'southern'
  | 'zazaki'
  | 'gorani';

export type SubDialect = {
  id: string;
  labelEn: string;
  region?: string;
  uiLocale: UiLocale;
};

export type DialectFamily = {
  id: DialectFamilyId;
  labelEn: string;
  uiLocale: UiLocale;
  scripts: string[];
  subDialects: SubDialect[];
};

type DialectsFile = {
  families: DialectFamily[];
  uiLocales: Array<{ code: UiLocale; labelEn: string; script: string; rtl: boolean }>;
  shoppingGlossary: Record<string, Partial<Record<UiLocale, string>>>;
  searchAliases: Record<string, string[]>;
};

const __dirname = dirname(fileURLToPath(import.meta.url));

function loadFile(): DialectsFile {
  const candidates = [
    join(__dirname, '../../data/kurdish-dialects.json'),
    join(process.cwd(), 'data/kurdish-dialects.json'),
    join(process.cwd(), 'server/data/kurdish-dialects.json')
  ];
  for (const p of candidates) {
    try {
      return JSON.parse(readFileSync(p, 'utf8')) as DialectsFile;
    } catch {
      /* try next */
    }
  }
  return {
    families: [],
    uiLocales: [],
    shoppingGlossary: {},
    searchAliases: {}
  };
}

const DATA = loadFile();

export const KURDISH_FAMILIES: DialectFamily[] = DATA.families || [];
export const KURDISH_UI_LOCALES = DATA.uiLocales || [];
export const SHOPPING_GLOSSARY = DATA.shoppingGlossary || {};
export const DIALECT_SEARCH_ALIASES = DATA.searchAliases || {};

const SUB_BY_ID = new Map<string, SubDialect & { familyId: DialectFamilyId }>();
for (const f of KURDISH_FAMILIES) {
  for (const s of f.subDialects || []) {
    SUB_BY_ID.set(s.id, { ...s, familyId: f.id });
  }
}

export function listSubDialectIds(): string[] {
  return [...SUB_BY_ID.keys()];
}

export function resolveUiLocale(raw: string | undefined | null): UiLocale {
  const t = String(raw || '')
    .trim()
    .toLowerCase();
  if (!t) return 'ckb';
  if (t === 'en' || t.startsWith('en-')) return 'en';
  if (t === 'ar' || t.startsWith('ar-')) return 'ar';
  if (t === 'kmr' || t.startsWith('kmr') || t === 'ku-latn' || t === 'ku-tr') return 'kmr';
  if (t === 'bad' || t.startsWith('bad') || t.includes('badini') || t.includes('bahdin'))
    return 'bad';
  if (t === 'hac' || t.startsWith('hac') || t.includes('hawram') || t.includes('hewram'))
    return 'hac';
  if (t === 'ckb' || t.startsWith('ckb') || t === 'ku' || t.startsWith('ku-')) return 'ckb';
  // southern / feyli / laki → nearest Sorani UI
  if (t.includes('feyl') || t.includes('kalhor') || t.includes('laki') || t.includes('southern'))
    return 'ckb';
  if (t.includes('zaza') || t.includes('dimli')) return 'kmr';
  return 'ckb';
}

export function uiLocaleLabel(locale: UiLocale): string {
  const hit = KURDISH_UI_LOCALES.find((u) => u.code === locale);
  return hit?.labelEn || locale;
}

export function isRtlUiLocale(locale: UiLocale): boolean {
  const hit = KURDISH_UI_LOCALES.find((u) => u.code === locale);
  if (hit) return hit.rtl;
  return locale === 'ar' || locale === 'ckb' || locale === 'bad' || locale === 'hac';
}

/** Flatten glossary lines for system prompts. */
export function shoppingGlossaryPromptBlock(locale: UiLocale): string {
  const lines: string[] = [];
  for (const [key, map] of Object.entries(SHOPPING_GLOSSARY)) {
    const preferred = map[locale] || map.ckb || map.en || '';
    const en = map.en || key;
    if (preferred) lines.push(`- ${key}: EN "${en}" → reply form "${preferred}"`);
  }
  return lines.join('\n');
}

/** Expand a raw query with dialect search aliases (local, no network). */
export function expandDialectSearchAliases(q: string): string[] {
  const raw = String(q || '').trim().toLowerCase();
  if (!raw) return [];
  const out = new Set<string>();
  const tokens = raw.split(/[^\p{L}\p{N}]+/u).filter((t) => t.length >= 2);
  for (const t of tokens) {
    out.add(t);
    const aliases = DIALECT_SEARCH_ALIASES[t];
    if (aliases) for (const a of aliases) out.add(String(a).toLowerCase());
  }
  // whole-phrase alias
  for (const [k, vals] of Object.entries(DIALECT_SEARCH_ALIASES)) {
    if (raw.includes(k)) for (const a of vals) out.add(String(a).toLowerCase());
  }
  return [...out].slice(0, 24);
}

/** Compact taxonomy blurb for Gemini system prompts. */
export function dialectTaxonomyPrompt(): string {
  const parts: string[] = [
    'Kurdish dialect families you must understand (map reply to nearest UI locale):'
  ];
  for (const f of KURDISH_FAMILIES) {
    const subs = (f.subDialects || []).map((s) => s.id).join(', ');
    parts.push(
      `- ${f.id} (${f.labelEn}) → UI ${f.uiLocale}; subdialects: ${subs}`
    );
  }
  parts.push(
    'UI locales: ckb=Sorani Arabic-script, kmr=Kurmanji Hawar Latin, bad=Badînî, hac=Hawrami/Hewramî, ar, en.'
  );
  return parts.join('\n');
}
