/**
 * Local ONNX multilingual embeddings via @huggingface/transformers.
 * Zero cloud AI tokens — model weights cached under server/.cache/transformers.
 */
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import fs from 'node:fs/promises';
import { ENV } from '../config/env.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SERVER_ROOT = path.resolve(__dirname, '../..');
const TRANSFORMERS_CACHE = path.join(SERVER_ROOT, '.cache', 'transformers');
const VECTOR_CACHE_DIR = path.join(SERVER_ROOT, '.cache', 'local-embeddings', 'e5-small-v1');

/** Xenova multilingual-e5-small (384-d, ONNX q8). */
export const LOCAL_EMBED_MODEL = 'Xenova/multilingual-e5-small';
export const LOCAL_EMBED_DIM = 384;

type FeatureExtractor = (
  text: string | string[],
  opts?: { pooling?: string; normalize?: boolean }
) => Promise<{ data: Float32Array | number[]; dims?: number[] }>;

let extractorPromise: Promise<FeatureExtractor> | null = null;
let warmBusy = false;

export function localEmbeddingsEnabled(): boolean {
  const v = String(ENV.LOCAL_EMBEDDINGS ?? '1').trim().toLowerCase();
  return v !== '0' && v !== 'false' && v !== 'off' && v !== 'no';
}

async function getExtractor(): Promise<FeatureExtractor | null> {
  if (!localEmbeddingsEnabled()) return null;
  if (!extractorPromise) {
    extractorPromise = (async () => {
      const { pipeline, env } = await import('@huggingface/transformers');
      env.cacheDir = TRANSFORMERS_CACHE;
      env.allowLocalModels = true;
      env.useFSCache = true;
      console.info('[localEmbedder] loading', LOCAL_EMBED_MODEL);
      const t0 = Date.now();
      const extractor = (await pipeline('feature-extraction', LOCAL_EMBED_MODEL, {
        dtype: 'q8'
      })) as FeatureExtractor;
      console.info('[localEmbedder] ready', Date.now() - t0, 'ms');
      return extractor;
    })().catch((err) => {
      extractorPromise = null;
      console.error('[localEmbedder] failed to load model', err);
      throw err;
    });
  }
  try {
    return await extractorPromise;
  } catch {
    return null;
  }
}

function toNumberArray(data: Float32Array | number[]): number[] {
  if (Array.isArray(data)) return data.map(Number);
  return Array.from(data);
}

function docHash(text: string): string {
  return createHash('sha1').update(text).digest('hex').slice(0, 16);
}

async function readDiskVector(productId: string, hash: string): Promise<number[] | null> {
  try {
    const file = path.join(VECTOR_CACHE_DIR, `${productId}.json`);
    const raw = await fs.readFile(file, 'utf8');
    const parsed = JSON.parse(raw) as { hash?: string; v?: number[] };
    if (parsed.hash !== hash || !Array.isArray(parsed.v) || parsed.v.length !== LOCAL_EMBED_DIM) {
      return null;
    }
    return parsed.v.map(Number);
  } catch {
    return null;
  }
}

async function writeDiskVector(productId: string, hash: string, v: number[]): Promise<void> {
  try {
    await fs.mkdir(VECTOR_CACHE_DIR, { recursive: true });
    const file = path.join(VECTOR_CACHE_DIR, `${productId}.json`);
    await fs.writeFile(file, JSON.stringify({ hash, v }), 'utf8');
  } catch (err) {
    console.warn('[localEmbedder] disk cache write failed', productId, err);
  }
}

async function embedRaw(texts: string[]): Promise<number[][]> {
  const extractor = await getExtractor();
  if (!extractor || !texts.length) return [];
  const out: number[][] = [];
  const batchSize = 8;
  for (let i = 0; i < texts.length; i += batchSize) {
    const batch = texts.slice(i, i + batchSize);
    const result = await extractor(batch.length === 1 ? batch[0]! : batch, {
      pooling: 'mean',
      normalize: true
    });
    if (batch.length === 1) {
      out.push(toNumberArray(result.data));
      continue;
    }
    // Batched: result.data is flat [batch * dim]
    const flat = toNumberArray(result.data);
    const dim = LOCAL_EMBED_DIM;
    for (let b = 0; b < batch.length; b++) {
      out.push(flat.slice(b * dim, (b + 1) * dim));
    }
  }
  return out;
}

/** E5 query prefix. */
export async function embedQuery(text: string): Promise<number[] | null> {
  const t = String(text || '').trim().slice(0, 512);
  if (!t) return null;
  const [vec] = await embedRaw([`query: ${t}`]);
  return vec?.length === LOCAL_EMBED_DIM ? vec : null;
}

/** E5 passage prefix for catalog documents. */
export async function embedPassage(text: string): Promise<number[] | null> {
  const t = String(text || '').trim().slice(0, 1200);
  if (!t) return null;
  const [vec] = await embedRaw([`passage: ${t}`]);
  return vec?.length === LOCAL_EMBED_DIM ? vec : null;
}

export type EmbeddableRow = {
  id: string;
  searchDocument?: string | null;
  name?: string | null;
  nameCkb?: string | null;
  nameAr?: string | null;
  brand?: string | null;
  category?: string | null;
  summary?: string | null;
  embedding?: number[] | null;
};

function passageText(row: EmbeddableRow): string {
  const doc = String(row.searchDocument || '').trim();
  if (doc) return doc.slice(0, 1200);
  return [row.name, row.nameCkb, row.nameAr, row.brand, row.category, row.summary]
    .map((s) => String(s || '').trim())
    .filter(Boolean)
    .join('\n')
    .slice(0, 1200);
}

/**
 * Fill missing embeddings on rows (disk cache → ONNX). Mutates `embedding` in place.
 * Caps work per call so index load / first search stay responsive.
 */
export async function ensureRowEmbeddings(
  rows: EmbeddableRow[],
  opts?: { maxCompute?: number; persistDisk?: boolean }
): Promise<number> {
  if (!localEmbeddingsEnabled() || !rows.length) return 0;
  const maxCompute = opts?.maxCompute ?? 256;
  const persistDisk = opts?.persistDisk !== false;

  const needCompute: Array<{ row: EmbeddableRow; text: string; hash: string }> = [];
  for (const row of rows) {
    if (row.embedding && row.embedding.length === LOCAL_EMBED_DIM) continue;
    const text = passageText(row);
    if (!text) continue;
    const hash = docHash(text);
    const cached = await readDiskVector(row.id, hash);
    if (cached) {
      row.embedding = cached;
      continue;
    }
    if (needCompute.length < maxCompute) {
      needCompute.push({ row, text, hash });
    }
  }

  if (!needCompute.length) return 0;

  const texts = needCompute.map((x) => `passage: ${x.text}`);
  const vectors = await embedRaw(texts);
  let filled = 0;
  for (let i = 0; i < needCompute.length; i++) {
    const vec = vectors[i];
    if (!vec || vec.length !== LOCAL_EMBED_DIM) continue;
    const item = needCompute[i]!;
    item.row.embedding = vec;
    filled++;
    if (persistDisk) {
      void writeDiskVector(item.row.id, item.hash, vec);
    }
  }
  return filled;
}

/** Background warm of an in-memory index (non-blocking). */
export function warmEmbeddingsInBackground(rows: EmbeddableRow[]): void {
  if (!localEmbeddingsEnabled() || warmBusy || !rows.length) return;
  const missing = rows.filter((r) => !r.embedding || r.embedding.length !== LOCAL_EMBED_DIM);
  if (!missing.length) return;
  warmBusy = true;
  void (async () => {
    try {
      let offset = 0;
      const chunk = 64;
      while (offset < missing.length) {
        const slice = missing.slice(offset, offset + chunk);
        await ensureRowEmbeddings(slice, { maxCompute: chunk });
        offset += chunk;
      }
      console.info('[localEmbedder] warm complete', missing.length, 'rows');
    } catch (err) {
      console.warn('[localEmbedder] warm failed', err);
    } finally {
      warmBusy = false;
    }
  })();
}

/** Preload model weights (optional startup). */
export async function preloadLocalEmbedder(): Promise<boolean> {
  if (!localEmbeddingsEnabled()) return false;
  const ex = await getExtractor();
  return !!ex;
}
