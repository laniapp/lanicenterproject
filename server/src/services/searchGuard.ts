import crypto from 'crypto';

const Q_MIN = 2;
const Q_MAX = 80;
const MEMO_TTL_MS = 4_000;
const MEMO_MAX = 400;

export type SearchQOk = { ok: true; q: string; qHash: string };
export type SearchQErr = { ok: false; status: number; error: string; errorKey: string };

/** Validate + normalize public AI search query. */
export function validateSearchQuery(raw: unknown): SearchQOk | SearchQErr {
  if (raw != null && typeof raw !== 'string') {
    return {
      ok: false,
      status: 400,
      error: 'Query must be a string.',
      errorKey: 'err_ai_query_invalid'
    };
  }
  let q = String(raw || '')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '')
    .normalize('NFKC')
    .trim();
  if (q.length < Q_MIN) {
    return {
      ok: false,
      status: 400,
      error: 'Query too short',
      errorKey: 'err_ai_query_short'
    };
  }
  if (q.length > Q_MAX) {
    q = q.slice(0, Q_MAX);
  }
  const qHash = crypto.createHash('sha256').update(q.toLowerCase()).digest('hex').slice(0, 16);
  return { ok: true, q, qHash };
}

type MemoEntry = { at: number; body: unknown };
const memo = new Map<string, MemoEntry>();

function memoKey(sellerId: string, q: string): string {
  return `${sellerId}::${q.toLowerCase()}`;
}

/** Short idempotent cache to blunt debounce storms / scripted repeats. */
export function getSearchMemo(sellerId: string, q: string): unknown | null {
  const key = memoKey(sellerId, q);
  const hit = memo.get(key);
  if (!hit) return null;
  if (Date.now() - hit.at > MEMO_TTL_MS) {
    memo.delete(key);
    return null;
  }
  return hit.body;
}

export function setSearchMemo(sellerId: string, q: string, body: unknown): void {
  if (memo.size >= MEMO_MAX) {
    const first = memo.keys().next().value;
    if (first) memo.delete(first);
  }
  memo.set(memoKey(sellerId, q), { at: Date.now(), body });
}

export function clearSearchMemo(): void {
  memo.clear();
}

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

/** Parse product ids query: drop junk; support empty=1 sentinel. */
export function parseProductIdsParam(idsRaw: string): {
  empty: boolean;
  ids: string[];
} {
  const parts = String(idsRaw || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean)
    .slice(0, 48);
  if (parts.length === 1 && parts[0] === '__none__') {
    return { empty: true, ids: [] };
  }
  const ids = parts.filter((id) => id !== '__none__' && UUID_RE.test(id));
  return { empty: false, ids };
}
