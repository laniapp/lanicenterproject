import sharp from 'sharp';
import { parseDataUrlImage, applyProductWatermark } from '../utils/imageStore.js';

function dataUrlMime(dataUrl: string): string {
  const m = dataUrl.match(/^data:(image\/[a-zA-Z0-9.+-]+);base64,/);
  return m?.[1] || 'image/jpeg';
}

/** Local studio: cutout → white canvas (IMGLY optional + sharp). */
export async function localStudioEnhance(input: Buffer): Promise<Buffer> {
  let cutBuf: Buffer | null = null;
  try {
    // Optional heavy dep (~700MB). If not installed, fall back to sharp-only studio.
    const { removeBackground } = await import('@imgly/background-removal-node');
    const blob = new Blob([new Uint8Array(input)], { type: 'image/webp' });
    const cutout = await removeBackground(blob);
    cutBuf = Buffer.from(await cutout.arrayBuffer());
  } catch (err) {
    console.warn('[productImage] bg-removal unavailable, sharp studio only', (err as Error)?.message || err);
  }

  const product = sharp(cutBuf || input, { failOn: 'none' }).rotate();
  const meta = await product.metadata();
  const pw = meta.width || 800;
  const ph = meta.height || 800;
  const side = Math.max(pw, ph);
  const canvas = Math.max(3600, Math.round(side * 1.08));
  const resized = await product
    .resize({
      width: Math.round(canvas * 0.88),
      height: Math.round(canvas * 0.88),
      fit: 'inside',
      withoutEnlargement: false
    })
    .png()
    .toBuffer();
  const rm = await sharp(resized).metadata();
  const rw = rm.width || canvas;
  const rh = rm.height || canvas;
  const left = Math.max(0, Math.floor((canvas - rw) / 2));
  const top = Math.max(0, Math.floor((canvas - rh) / 2));

  return sharp({
    create: {
      width: canvas,
      height: canvas,
      channels: 3,
      background: { r: 255, g: 255, b: 255 }
    }
  })
    .composite([{ input: resized, left, top }])
    .jpeg({ quality: 98, mozjpeg: true, chromaSubsampling: '4:4:4' })
    .toBuffer();
}

/** @deprecated Prefer applyProductWatermark from imageStore (used on product save). */
export async function compositeLogoTopRight(photo: Buffer): Promise<Buffer> {
  return applyProductWatermark(photo);
}

function parseImageInput(imageInput: unknown): { buffer: Buffer; mime: string } | null {
  const asString = String(imageInput || '').trim();
  if (!asString) return null;
  if (asString.startsWith('data:')) {
    const buffer = parseDataUrlImage(asString);
    if (!buffer) return null;
    return { buffer, mime: dataUrlMime(asString) };
  }
  // Raw base64 (no data-url prefix)
  try {
    const buffer = Buffer.from(asString, 'base64');
    if (!buffer.length) return null;
    return { buffer, mime: 'image/jpeg' };
  } catch {
    return null;
  }
}

/**
 * Explicit background remove → white studio canvas (IMGLY cutout + sharp).
 * Used by the Flutter product image editor "Remove background" action.
 */
export async function removeProductBackground(imageInput: unknown): Promise<Buffer | null> {
  const parsed = parseImageInput(imageInput);
  if (!parsed) return null;
  return localStudioEnhance(parsed.buffer);
}

/**
 * Upload enhance: local studio only (no cloud AI).
 * Brand watermark is applied later in saveOptimizedUpload.
 */
export async function enhanceProductUpload(imageInput: unknown): Promise<Buffer | null> {
  const asString = String(imageInput || '').trim();
  if (!asString) return null;

  let input: Buffer | null = null;
  if (asString.startsWith('data:')) {
    input = parseDataUrlImage(asString);
  }
  if (!input) return null;

  try {
    const enhanced = await localStudioEnhance(input);
    console.info('[productImage] enhance via local-studio');
    return enhanced;
  } catch (err) {
    console.warn('[productImage] local studio failed', err);
    return input;
  }
}

export function normalizeImagesInput(body: any): string[] {
  const out: string[] = [];
  const push = (v: unknown) => {
    const s = String(v || '').trim();
    if (!s) return;
    if (out.length >= 5) return;
    out.push(s);
  };

  if (Array.isArray(body?.images)) {
    for (const item of body.images) push(item);
  }
  // Legacy single field
  if (out.length === 0 && body?.image) push(body.image);
  else if (body?.image && !out.includes(String(body.image).trim())) {
    const primary = String(body.image).trim();
    if (primary && !out.includes(primary)) out.unshift(primary);
    while (out.length > 5) out.pop();
  }
  return out.slice(0, 5);
}
