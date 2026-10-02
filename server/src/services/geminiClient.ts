import OpenAI from 'openai';
import { ENV } from '../config/env.js';

/**
 * App AI via Google Gemini OpenAI-compatible API (default),
 * or any OpenAI-compatible proxy (optional g4f for local/dev).
 *
 * Not Cursor Cloud Agents (`crsr_…`) — those cannot serve low-latency app AI.
 */

const DEFAULT_BASE_URL =
  'https://generativelanguage.googleapis.com/v1beta/openai';
const DEFAULT_MODEL = 'gemini-3.5-flash-lite';
const DEFAULT_FALLBACKS = 'gemini-2.5-flash,gemini-2.0-flash';

/** Never log full API keys. */
export function redactSecret(raw: string): string {
  const s = String(raw || '').trim();
  if (!s) return '(empty)';
  if (s.length <= 8) return '***';
  return `${s.slice(0, 4)}…${s.slice(-4)} (${s.length} chars)`;
}

function baseUrl(): string {
  return (
    String(ENV.GEMINI_BASE_URL || DEFAULT_BASE_URL).trim().replace(/\/+$/, '') ||
    DEFAULT_BASE_URL
  );
}

function apiKey(): string {
  return String(ENV.GEMINI_API_KEY || '').trim();
}

function isGoogleEndpoint(url: string): boolean {
  return /generativelanguage\.googleapis\.com/i.test(url);
}

function isG4fStyleEndpoint(url: string): boolean {
  return /127\.0\.0\.1:1337|localhost:1337|\/v1$/i.test(url) && !isGoogleEndpoint(url);
}

/** Optional provider pin for g4f-style proxies only. */
function geminiProvider(): string {
  if (isGoogleEndpoint(baseUrl())) return '';
  return String(ENV.GEMINI_PROVIDER || '').trim();
}

function modelChain(): string[] {
  const primary = geminiModel();
  const raw = String(ENV.GEMINI_FALLBACK_MODELS || DEFAULT_FALLBACKS).trim();
  const extras = raw
    .split(/[,;\s]+/)
    .map((s) => s.trim())
    .filter(Boolean)
    .filter((m) => m !== primary)
    .filter((m) => !/^gemini-pro$/i.test(m) && !/^geminipro$/i.test(m));
  const chain = [primary, ...extras].filter(
    (m) => !/^gemini-pro$/i.test(m) && !/^geminipro$/i.test(m)
  );
  return [...new Set(chain)];
}

export function geminiConfigured(): boolean {
  const flag = String(ENV.GEMINI_ENABLED ?? '1').trim().toLowerCase();
  if (flag === '0' || flag === 'false' || flag === 'off') return false;
  if (!baseUrl()) return false;
  const key = apiKey();
  if (!key) return false;
  if (/^crsr_/i.test(key)) return false;
  return true;
}

export function geminiModel(): string {
  return String(ENV.GEMINI_MODEL || DEFAULT_MODEL).trim() || DEFAULT_MODEL;
}

/** Safe status for health endpoints — never includes the raw key. */
export function geminiPublicStatus(): {
  configured: boolean;
  model: string;
  baseHost: string;
  keyHint: string;
} {
  let host = '';
  try {
    host = new URL(baseUrl()).host;
  } catch {
    host = 'invalid';
  }
  return {
    configured: geminiConfigured(),
    model: geminiModel(),
    baseHost: host,
    keyHint: redactSecret(apiKey())
  };
}

function assertUsableKey(): void {
  const key = apiKey();
  if (!key) {
    throw new Error(
      'GEMINI_API_KEY missing. Prefer a dedicated Google AI Studio key (https://aistudio.google.com/apikey) or a GCP key restricted to Generative Language API only — never reuse Firebase Android/Browser keys.'
    );
  }
  if (/^crsr_/i.test(key)) {
    throw new Error(
      'GEMINI_API_KEY looks like a Cursor API key (crsr_…). App AI needs a Google AI Studio / Generative Language key — Cursor Cloud Agents cannot power the shopping chatbot.'
    );
  }
  if (key === 'g4f' && isGoogleEndpoint(baseUrl())) {
    throw new Error(
      'GEMINI_API_KEY=g4f is for local g4f only. Set a Google AI Studio key for Gemini Flash.'
    );
  }
  // Soft warn: very short keys are almost never valid Gemini secrets.
  if (key.length < 20 && key !== 'dummy' && key !== 'anonymous') {
    console.warn(
      '[gemini] GEMINI_API_KEY looks unusually short:',
      redactSecret(key)
    );
  }
}

function getClient(): OpenAI {
  assertUsableKey();
  const key = apiKey();
  const anonymous = key === 'dummy' || key === 'anonymous';
  return new OpenAI({
    apiKey: anonymous ? 'unused' : key,
    baseURL: baseUrl(),
    fetch: (async (url: any, init?: any) => {
      const headers = new Headers(init?.headers || {});
      if (anonymous) {
        headers.delete('Authorization');
      }
      return globalThis.fetch(url, { ...init, headers });
    }) as any,
  });
}

function extractJsonObject(raw: string): any | null {
  const text = String(raw || '').trim();
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch {
    /* try fenced / embedded */
  }
  const fence = text.match(/```(?:json)?\s*([\s\S]*?)```/i);
  if (fence?.[1]) {
    try {
      return JSON.parse(fence[1].trim());
    } catch {
      /* continue */
    }
  }
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start >= 0 && end > start) {
    try {
      return JSON.parse(text.slice(start, end + 1));
    } catch {
      return null;
    }
  }
  const a0 = text.indexOf('[');
  const a1 = text.lastIndexOf(']');
  if (a0 >= 0 && a1 > a0) {
    try {
      return JSON.parse(text.slice(a0, a1 + 1));
    } catch {
      return null;
    }
  }
  return null;
}

export type GeminiGenerateOpts = {
  prompt: string;
  system?: string;
  googleSearch?: boolean;
  temperature?: number;
  timeoutMs?: number;
  maxTokens?: number;
  /** Skip global AI queue (use for latency-sensitive search expand). */
  skipQueue?: boolean;
  /** Only try the primary model (no fallbacks). */
  primaryOnly?: boolean;
};

let geminiChain: Promise<unknown> = Promise.resolve();

function enqueueGemini<T>(fn: () => Promise<T>): Promise<T> {
  const run = geminiChain.then(fn, fn);
  geminiChain = run.then(
    () => undefined,
    () => undefined
  );
  return run;
}

async function sleep(ms: number) {
  await new Promise((r) => setTimeout(r, ms));
}

function isRetryableModelError(msg: string): boolean {
  return /429|402|queue full|rate.?limit|timeout|aborted|too long|文字过长|删减|try again|请求过多|限流|过两分钟|aichatos|model not found|not found|payment required|RESOURCE_EXHAUSTED|unavailable/i.test(
    msg
  );
}

function looksLikeProviderJunk(text: string): boolean {
  const t = String(text || '');
  if (!t.trim()) return true;
  if (/请求过多|限流|过两分钟|aichatos|目前限制了每小时/i.test(t)) return true;
  if (/PaymentRequired|No cake credits|Queue full|API key budget/i.test(t))
    return true;
  return false;
}

export type GeminiChatMessage = {
  role: 'user' | 'assistant' | 'system';
  content: string;
};

export type GeminiChatOpts = {
  messages: GeminiChatMessage[];
  system?: string;
  temperature?: number;
  timeoutMs?: number;
  maxTokens?: number;
  skipQueue?: boolean;
  primaryOnly?: boolean;
};

async function geminiChatCompletions(opts: GeminiChatOpts): Promise<string> {
  if (!geminiConfigured()) {
    assertUsableKey();
    throw new Error('AI endpoint disabled');
  }

  const run = async () => {
    const messages: OpenAI.Chat.ChatCompletionMessageParam[] = [];
    if (opts.system) {
      messages.push({ role: 'system', content: opts.system });
    }
    for (const m of opts.messages) {
      const content = String(m.content || '').trim();
      if (!content) continue;
      if (m.role === 'system') {
        messages.push({ role: 'system', content });
      } else if (m.role === 'assistant') {
        messages.push({ role: 'assistant', content });
      } else {
        messages.push({ role: 'user', content });
      }
    }
    if (!messages.some((m) => m.role === 'user')) {
      throw new Error('AI chat requires a user message');
    }

    const provider = geminiProvider();
    const models = opts.primaryOnly ? [geminiModel()] : modelChain();
    let lastErr: Error | null = null;
    const defaultTimeout = opts.skipQueue ? 20000 : 45000;

    for (let mi = 0; mi < models.length; mi++) {
      const model = models[mi]!;
      const body: Record<string, unknown> = {
        model,
        messages,
        temperature: opts.temperature ?? 0.2,
        max_tokens: opts.maxTokens ?? 400,
      };
      if (provider && isG4fStyleEndpoint(baseUrl())) {
        body.provider = provider;
      }

      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), opts.timeoutMs ?? defaultTimeout);
      try {
        const completion = await getClient().chat.completions.create(
          body as unknown as OpenAI.Chat.ChatCompletionCreateParamsNonStreaming,
          { signal: ctrl.signal }
        );
        const text = String(completion.choices?.[0]?.message?.content || '').trim();
        if (looksLikeProviderJunk(text)) {
          lastErr = new Error(text.slice(0, 120) || 'Provider rate-limited');
          if (mi === models.length - 1) break;
          await sleep(400 + mi * 200);
          continue;
        }
        return text;
      } catch (err: any) {
        if (err?.name === 'AbortError') {
          lastErr = new Error('AI request timed out');
        } else {
          const msg =
            err?.error?.message ||
            err?.message ||
            'AI request failed';
          lastErr = new Error(String(msg).slice(0, 300));
        }
        if (!isRetryableModelError(lastErr.message) || mi === models.length - 1) {
          break;
        }
        await sleep(400 + mi * 200);
      } finally {
        clearTimeout(timer);
      }
    }
    throw lastErr || new Error('AI request failed');
  };

  if (opts.skipQueue) return run();
  return enqueueGemini(run);
}

export async function geminiGenerateText(opts: GeminiGenerateOpts): Promise<string> {
  return geminiChatCompletions({
    system: opts.system,
    messages: [{ role: 'user', content: opts.prompt }],
    temperature: opts.temperature,
    timeoutMs: opts.timeoutMs,
    maxTokens: opts.maxTokens,
    skipQueue: opts.skipQueue,
    primaryOnly: opts.primaryOnly,
  });
}

/** Multi-turn chat for the in-app shopping assistant. */
export async function geminiChat(opts: GeminiChatOpts): Promise<string> {
  return geminiChatCompletions(opts);
}

export async function geminiGenerateJson<T = any>(
  opts: GeminiGenerateOpts
): Promise<T> {
  const text = await geminiGenerateText({
    ...opts,
    prompt: `${opts.prompt}\nJSON only.`,
  });
  const parsed = extractJsonObject(text);
  if (parsed == null) {
    throw new Error('AI returned non-JSON');
  }
  return parsed as T;
}
