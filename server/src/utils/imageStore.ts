import fs from 'fs/promises';
import path from 'path';
import sharp from 'sharp';
import { PATHS } from '../config/paths.js';

export const PUBLIC_ROOT = PATHS.PUBLIC_ROOT;
export const UPLOADS_ROOT = PATHS.UPLOADS_ROOT;

/**
 * Local image optimizer (Sharp) — no third-party API.
 *
 * Goal: smallest file that still looks sharp on phones & catalog grids.
 * At ~250–320KB WebP / product image, 20k products × 5 images ≈ 25–32GB.
 *
 * Pipeline: WebP (primary) + JPEG fallback; optional AVIF polish via IMAGE_ALLOW_AVIF=1.
 * Never upscales. Drop quality gently, then shrink edge.
 */
export const IMAGE_TARGET_BYTES = 400 * 1024;
export const AVATAR_TARGET_BYTES = 90 * 1024;
export const BRAND_TARGET_BYTES = 200 * 1024;

const PRODUCT_MAX_EDGE = 1800;
const PRODUCT_MIN_EDGE = 1100;
const AVATAR_MAX_EDGE = 512;
const AVATAR_MIN_EDGE = 256;
const BRAND_MAX_EDGE = 1200;
const BRAND_MIN_EDGE = 640;

export type UploadKind = 'products' | 'avatars' | 'brand';
export type OptimizedExt = 'avif' | 'webp' | 'jpg';

const ensureDir = async (dir: string) => {
  await fs.mkdir(dir, { recursive: true });
};

/** Safe basename from product SKU / id codes like P-0001 */
export const sanitizeImageStem = (raw: string, fallback = 'image') => {
  const cleaned = String(raw || '')
    .trim()
    .replace(/[^a-zA-Z0-9._-]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '')
    .slice(0, 80);
  return cleaned || fallback;
};

export const sanitizeSellerId = (sellerId: string) => {
  const cleaned = String(sellerId || '')
    .trim()
    .replace(/[^a-zA-Z0-9._-]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '')
    .slice(0, 80);
  if (!cleaned) throw new Error('sellerId is required for uploads');
  return cleaned;
};

export const parseDataUrlImage = (dataUrl: unknown): Buffer | null => {
  const raw = String(dataUrl || '');
  const match = raw.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.+)$/);
  if (!match?.[1]) return null;
  try {
    return Buffer.from(match[1], 'base64');
  } catch {
    return null;
  }
};

/** Absolute URL path under /uploads (unsigned). Sign at response time via signedMedia. */
export const toPublicPath = (relativeUnderPublic: string) => {
  const rel = String(relativeUnderPublic || '').replace(/\\/g, '/').replace(/^\/+/, '');
  return `/${rel}`;
};

const kindDefaults = (kind: UploadKind) => {
  if (kind === 'avatars') {
    return {
      targetBytes: AVATAR_TARGET_BYTES,
      maxEdge: AVATAR_MAX_EDGE,
      minEdge: AVATAR_MIN_EDGE,
      startQuality: 82
    };
  }
  if (kind === 'brand') {
    return {
      targetBytes: BRAND_TARGET_BYTES,
      maxEdge: BRAND_MAX_EDGE,
      minEdge: BRAND_MIN_EDGE,
      startQuality: 84
    };
  }
  return {
    targetBytes: IMAGE_TARGET_BYTES,
    maxEdge: PRODUCT_MAX_EDGE,
    minEdge: PRODUCT_MIN_EDGE,
    startQuality: 88
  };
};

/** Fast path each attempt: WebP + JPEG. AVIF is a one-shot polish at the end. */
async function encodeFastCandidates(
  base: ReturnType<typeof sharp>,
  quality: number
): Promise<Array<{ buffer: Buffer; ext: OptimizedExt }>> {
  const out: Array<{ buffer: Buffer; ext: OptimizedExt }> = [];
  try {
    out.push({
      buffer: await base.clone().webp({ quality, effort: 5, smartSubsample: true }).toBuffer(),
      ext: 'webp'
    });
  } catch {
    /* ignore */
  }
  try {
    out.push({
      buffer: await base
        .clone()
        .jpeg({ quality: Math.min(92, quality + 2), mozjpeg: true, chromaSubsampling: '4:2:0' })
        .toBuffer(),
      ext: 'jpg'
    });
  } catch {
    /* ignore */
  }
  return out;
}

async function tryAvifPolish(
  input: Buffer,
  edge: number,
  quality: number,
  current: { buffer: Buffer; ext: OptimizedExt }
): Promise<{ buffer: Buffer; ext: OptimizedExt }> {
  // Off by default: Flutter CachedNetworkImage / older Android decode WebP reliably; AVIF is riskier.
  // Enable with IMAGE_ALLOW_AVIF=1 when all clients support AVIF.
  if (String(process.env.IMAGE_ALLOW_AVIF || '').trim() !== '1') return current;
  try {
    const avif = await sharp(input, { failOn: 'none' })
      .rotate()
      .resize({ width: edge, height: edge, fit: 'inside', withoutEnlargement: true })
      .avif({ quality: Math.max(55, quality - 4), effort: 3, chromaSubsampling: '4:2:0' })
      .toBuffer();
    if (avif.length < current.buffer.length * 0.9) {
      return { buffer: avif, ext: 'avif' };
    }
  } catch {
    /* libavif missing or encode failed */
  }
  return current;
}

/** Prefer WebP when close; always pick smallest under budget when possible. */
function pickBest(
  candidates: Array<{ buffer: Buffer; ext: OptimizedExt }>,
  targetBytes: number,
  quality: number,
  edge: number
): { buffer: Buffer; ext: OptimizedExt; score: number } | null {
  if (!candidates.length) return null;
  let best: { buffer: Buffer; ext: OptimizedExt; score: number } | null = null;
  const formatBonus = (ext: OptimizedExt) => (ext === 'webp' ? 20 : ext === 'avif' ? 25 : 0);

  for (const c of candidates) {
    const under = c.buffer.length <= targetBytes;
    const score =
      (under ? 1_000_000_000 - c.buffer.length : -c.buffer.length) +
      quality * 100 +
      edge +
      formatBonus(c.ext);
    if (!best || score > best.score) best = { ...c, score };
  }
  return best;
}

/**
 * Encode for storage. Public entry for any upload path (products, avatars, brand).
 */
export async function optimizeImageBuffer(
  input: Buffer,
  {
    targetBytes = IMAGE_TARGET_BYTES,
    maxEdge = PRODUCT_MAX_EDGE,
    minEdge = PRODUCT_MIN_EDGE,
    startQuality = 84
  }: {
    targetBytes?: number;
    maxEdge?: number;
    minEdge?: number;
    startQuality?: number;
  } = {}
): Promise<{ buffer: Buffer; ext: OptimizedExt }> {
  let edge = maxEdge;
  let quality = startQuality;
  let best: { buffer: Buffer; ext: OptimizedExt; score: number } | null = null;
  let bestEdge = edge;
  let bestQuality = quality;

  for (let attempt = 0; attempt < 14; attempt += 1) {
    const base = sharp(input, { failOn: 'none' })
      .rotate()
      .resize({
        width: edge,
        height: edge,
        fit: 'inside',
        withoutEnlargement: true
      });

    const candidates = await encodeFastCandidates(base, quality);
    const picked = pickBest(candidates, targetBytes, quality, edge);
    if (!picked) break;

    if (!best || picked.score > best.score) {
      best = picked;
      bestEdge = edge;
      bestQuality = quality;
    }
    if (picked.buffer.length <= targetBytes) break;

    // Prefer keeping quality high; only shrink edge after q hits ~80.
    if (quality > 80) {
      quality -= 2;
    } else if (edge > minEdge) {
      edge = Math.max(minEdge, Math.floor(edge * 0.9));
      quality = Math.min(startQuality, quality + 3);
    } else if (quality > 74) {
      quality -= 2;
    } else {
      break;
    }
  }

  if (!best) {
    const buffer = await sharp(input, { failOn: 'none' })
      .rotate()
      .resize({ width: minEdge, height: minEdge, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 70, effort: 5 })
      .toBuffer();
    return { buffer, ext: 'webp' };
  }

  const polished = await tryAvifPolish(input, bestEdge, bestQuality, {
    buffer: best.buffer,
    ext: best.ext
  });
  return polished;
}

async function loadBrandWordmark(): Promise<Buffer | null> {
  try {
    const buf = await fs.readFile(path.join(PUBLIC_ROOT, 'logo-wordmark.svg'));
    return buf.length > 0 ? buf : null;
  } catch {
    return null;
  }
}

/** Semi-transparent brand lockup in the bottom-right corner (product photos). */
export async function applyProductWatermark(photo: Buffer): Promise<Buffer> {
  const logoRaw = await loadBrandWordmark();
  if (!logoRaw) return photo;

  const base = sharp(photo, { failOn: 'none' }).ensureAlpha().rotate();
  const meta = await base.metadata();
  const w = meta.width || 800;
  const h = meta.height || 800;
  const logoW = Math.max(100, Math.round(w * 0.26));
  const logo = await sharp(logoRaw, { failOn: 'none' })
    .resize({ width: logoW, withoutEnlargement: true })
    .ensureAlpha()
    .png()
    .toBuffer();

  const faded = await sharp(logo)
    .ensureAlpha()
    .composite([
      {
        input: Buffer.from([255, 255, 255, Math.round(255 * 0.58)]),
        raw: { width: 1, height: 1, channels: 4 },
        tile: true,
        blend: 'dest-in'
      }
    ])
    .png()
    .toBuffer();

  const logoMeta = await sharp(faded).metadata();
  const lw = logoMeta.width || logoW;
  const lh = logoMeta.height || Math.round(logoW * (64 / 248));
  const margin = Math.max(14, Math.round(w * 0.028));
  const left = Math.max(0, w - lw - margin);
  const top = Math.max(0, h - lh - margin);

  return base
    .composite([{ input: faded, left, top, blend: 'over' }])
    .jpeg({ quality: 90, mozjpeg: true })
    .toBuffer();
}

/** uploads/organizations/{sellerId}/{kind}/{stem}.ext */
export async function saveOptimizedUpload(
  input: Buffer,
  kind: UploadKind,
  stem: string,
  sellerId: string,
  opts?: { watermark?: boolean }
): Promise<{ relativePath: string; publicUrl: string; bytes: number; ext: OptimizedExt }> {
  const org = sanitizeSellerId(sellerId);
  const defaults = kindDefaults(kind);
  let working = input;
  const wantWatermark = opts?.watermark === true && kind === 'products';
  if (wantWatermark) {
    try {
      working = await applyProductWatermark(input);
    } catch (err) {
      console.warn('[imageStore] product watermark failed', err);
      working = input;
    }
  }
  const { buffer, ext } = await optimizeImageBuffer(working, defaults);
  const safeStem = sanitizeImageStem(stem);
  const dir = path.join(UPLOADS_ROOT, 'organizations', org, kind);
  await ensureDir(dir);
  const filename = `${safeStem}.${ext}`;
  const abs = path.join(dir, filename);
  await fs.writeFile(abs, buffer);
  const relativePath = path.posix.join('uploads', 'organizations', org, kind, filename);
  return {
    relativePath,
    publicUrl: toPublicPath(relativePath),
    bytes: buffer.length,
    ext
  };
}

/** Accept either a data URL or an already-public /uploads path. Requires sellerId for new files. */
export async function persistUploadedImage(
  imageInput: unknown,
  kind: UploadKind,
  stem: string,
  sellerId: string,
  opts?: { watermark?: boolean }
): Promise<string | null> {
  if (imageInput == null || imageInput === '') return null;
  const asString = String(imageInput).trim();
  if (!asString) return null;

  // Already a stored file path — keep as-is.
  if (
    !asString.startsWith('data:')
    && (asString.startsWith('/uploads/')
      || asString.startsWith('uploads/')
      || asString.startsWith('/admin/uploads/'))
  ) {
    if (asString.startsWith('/admin/')) return asString.replace(/^\/admin/, '') || asString;
    if (asString.startsWith('/')) return asString;
    const rel = asString.replace(/^\/+/, '');
    return toPublicPath(rel.startsWith('uploads/') ? rel : `uploads/${rel}`);
  }

  const buf = parseDataUrlImage(asString);
  if (!buf) return null;
  const saved = await saveOptimizedUpload(buf, kind, stem, sellerId, opts);
  return saved.publicUrl;
}

/** Map `/uploads/...` public path to absolute file under UPLOADS_ROOT (honours LANI_DATA_ROOT). */
export function resolveUploadAbsPath(rawPath: string): string | null {
  let s = String(rawPath || '').trim();
  if (!s) return null;
  try {
    if (/^https?:\/\//i.test(s)) s = new URL(s).pathname;
  } catch {
    /* keep */
  }
  s = s.split('?')[0].split('#')[0];
  if (s.startsWith('/admin/uploads/')) s = s.replace(/^\/admin/, '');
  if (!s.startsWith('/uploads/')) return null;
  const uploadsRel = s.replace(/^\/uploads\/?/, '');
  if (!uploadsRel || uploadsRel.includes('..')) return null;
  const abs = path.join(UPLOADS_ROOT, uploadsRel);
  if (!abs.startsWith(UPLOADS_ROOT) || abs.includes('..')) return null;
  return abs;
}

export async function unlinkPublicUpload(
  publicUrl: string | null | undefined,
  sellerId?: string | null
) {
  if (!publicUrl) return;
  const raw = String(publicUrl);
  const marker = '/uploads/';
  const idx = raw.indexOf(marker);
  if (idx === -1) return;
  const rel = raw.slice(idx + 1); // uploads/...
  if (!rel.startsWith('uploads/') || rel.includes('..')) return;

  if (sellerId) {
    const org = sanitizeSellerId(sellerId);
    const allowed = `uploads/organizations/${org}/`;
    if (rel.startsWith('uploads/organizations/') && !rel.startsWith(allowed)) {
      return;
    }
  }

  const abs = resolveUploadAbsPath(raw);
  if (!abs) return;
  try {
    await fs.unlink(abs);
  } catch {
    /* missing is fine */
  }
}

/** Unlink many upload paths (deduped). Skips external http(s) URLs. */
export async function unlinkPublicUploads(
  urls: Array<string | null | undefined>,
  sellerId?: string | null
) {
  const seen = new Set<string>();
  for (const u of urls) {
    const s = String(u || '').trim().split('?')[0];
    if (!s || seen.has(s) || /^https?:\/\//i.test(s)) continue;
    seen.add(s);
    await unlinkPublicUpload(s, sellerId);
  }
}
