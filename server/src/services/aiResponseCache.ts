import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

type CacheEntry = { value: string; at: number };

const MAX_MEMORY = 500;
const memory = new Map<string, CacheEntry>();

function cacheDir(): string {
  const root =
    process.env.LANI_DATA_ROOT ||
    process.env.LANICENTER_SERVER_ROOT ||
    path.join(process.cwd(), 'data');
  return path.join(root, 'ai-response-cache');
}

export function aiCacheKey(parts: {
  model: string;
  taskType: string;
  dialect: string;
  normalizedInput: string;
}): string {
  const raw = [
    parts.model,
    parts.taskType,
    parts.dialect,
    parts.normalizedInput,
  ].join('\n|\n');
  return crypto.createHash('sha256').update(raw, 'utf8').digest('hex');
}

export function aiCacheGet(key: string): string | null {
  const mem = memory.get(key);
  if (mem) {
    memory.delete(key);
    memory.set(key, mem);
    return mem.value;
  }
  try {
    const fp = path.join(cacheDir(), `${key}.txt`);
    if (!fs.existsSync(fp)) return null;
    const value = fs.readFileSync(fp, 'utf8');
    memory.set(key, { value, at: Date.now() });
    trimMemory();
    return value;
  } catch {
    return null;
  }
}

export function aiCacheSet(key: string, value: string): void {
  const entry = { value, at: Date.now() };
  memory.set(key, entry);
  trimMemory();
  try {
    const dir = cacheDir();
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, `${key}.txt`), value, 'utf8');
  } catch {
    /* disk optional */
  }
}

function trimMemory() {
  while (memory.size > MAX_MEMORY) {
    const first = memory.keys().next().value;
    if (first == null) break;
    memory.delete(first);
  }
}
