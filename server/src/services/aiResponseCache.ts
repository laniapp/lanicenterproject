import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

type CacheEntry = { value: string; at: number };

/** In-memory LRU for hot repeats (translations, normalize, identical prompts). */
const MAX_MEMORY = 2000;
/** Disk entries older than this are ignored/deleted (30 days — cheap "memory"). */
const DISK_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const MAX_DISK_FILES = 5000;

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
    const st = fs.statSync(fp);
    if (Date.now() - st.mtimeMs > DISK_TTL_MS) {
      try {
        fs.unlinkSync(fp);
      } catch {
        /* ignore */
      }
      return null;
    }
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
    trimDisk(dir);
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

function trimDisk(dir: string) {
  try {
    const files = fs
      .readdirSync(dir)
      .filter((f) => f.endsWith('.txt'))
      .map((f) => {
        const fp = path.join(dir, f);
        const st = fs.statSync(fp);
        return { fp, mtime: st.mtimeMs };
      })
      .sort((a, b) => a.mtime - b.mtime);
    const now = Date.now();
    for (const f of files) {
      if (now - f.mtime > DISK_TTL_MS) {
        try {
          fs.unlinkSync(f.fp);
        } catch {
          /* ignore */
        }
      }
    }
    const left = files.filter((f) => fs.existsSync(f.fp));
    while (left.length > MAX_DISK_FILES) {
      const oldest = left.shift();
      if (!oldest) break;
      try {
        fs.unlinkSync(oldest.fp);
      } catch {
        /* ignore */
      }
    }
  } catch {
    /* ignore */
  }
}
