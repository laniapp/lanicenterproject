import OpenAI from 'openai';
import { ENV } from '../config/env.js';
import { aiCacheGet, aiCacheKey, aiCacheSet } from './aiResponseCache.js';
import {
  normalizeKurdishText,
  resolveKurdishDialect,
  type KurdishDialect,
} from './kurdishNormalize.js';
import {
  buildFastSystemPrompt,
  buildKurdishSystemPrompt,
  systemAlreadyHasKurdishLaws,
} from './kurdishPrompts.js';

/**
 * App AI via MWAPI (default) or any OpenAI-compatible gateway.
 * Not Cursor Cloud Agents (`crsr_…`).
 */

const DEFAULT_BASE_URL = 'https://api.mwapi.dev/v1';
const DEFAULT_FAST = 'claude-haiku-5-5';
const DEFAULT_KURDISH = 'claude-sonnet-5-5';

export type AiTaskType = 'fast' | 'kurdish' | 'research';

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
  return (
    /127\.0\.0\.1:1337|localhost:1337|\/v1$/i.test(url) && !isGoogleEndpoint(url)
  );
}

function isMwapiEndpoint(url: string): boolean {
  return /mwapi\.dev/i.test(url);
}

/** Optional provider pin for g4f-style proxies only. */
function geminiProvider(): string {
  if (isGoogleEndpoint(baseUrl())) return '';
  return String(ENV.GEMINI_PROVIDER || '').trim();
}

function splitModels(raw: string): string[] {
  return String(raw || '')
    .split(/[,;\s]+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

function modelChainFor(task: AiTaskType): string[] {
  if (task === 'fast') {
    const primary = String(ENV.AI_MODEL_FAST || DEFAULT_FAST).trim() || DEFAULT_FAST;
    const extras = splitModels(ENV.AI_MODEL_FAST_FALLBACK || 'claude-haiku-4-5');
    return [...new Set([primary, ...extras.filter((m) => m !== primary)])];
  }
  if (task === 'research') {
    const primary =
      String(ENV.AI_MODEL_RESEARCH || ENV.AI_MODEL_KURDISH || DEFAULT_KURDISH).trim() ||
      DEFAULT_KURDISH;
    const extras = splitModels(ENV.AI_MODEL_RESEARCH_FALLBACK || 'claude-sonnet-4-6');
    return [...new Set([primary, ...extras.filter((m) => m !== primary)])];
  }
  const primary =
    String(ENV.AI_MODEL_KURDISH || ENV.GEMINI_MODEL || DEFAULT_KURDISH).trim() ||
    DEFAULT_KURDISH;
  const extras = splitModels(
    ENV.AI_MODEL_KURDISH_FALLBACK ||
      ENV.GEMINI_FALLBACK_MODELS ||
      'claude-sonnet-4-6,claude-sonnet-5'
  );
  return [...new Set([primary, ...extras.filter((m) => m !== primary)])];
}

function modelChain(): string[] {
  return modelChainFor('kurdish');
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
  return modelChainFor('kurdish')[0] || DEFAULT_KURDISH;
}

export function aiModelFast(): string {
  return modelChainFor('fast')[0] || DEFAULT_FAST;
}

export function aiModelKurdish(): string {
  return modelChainFor('kurdish')[0] || DEFAULT_KURDISH;
}

/** Safe status for health endpoints — never includes the raw key. */
export function geminiPublicStatus(): {
  configured: boolean;
  model: string;
  modelFast: string;
  modelKurdish: string;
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
    modelFast: aiModelFast(),
    modelKurdish: aiModelKurdish(),
    baseHost: host,
    keyHint: redactSecret(apiKey()),
  };
}

function assertUsableKey(): void {
  const key = apiKey();
  if (!key) {
    throw new Error(
      'MWAPI_API_KEY / GEMINI_API_KEY missing. Set MWAPI_API_KEY in server/.env (never commit).'
    );
  }
  if (/^crsr_/i.test(key)) {
    throw new Error(
      'API key looks like a Cursor key (crsr_…). Use MWAPI_API_KEY for app AI.'
    );
  }
  if (key === 'g4f' && isGoogleEndpoint(baseUrl())) {
    throw new Error(
      'GEMINI_API_KEY=g4f is for local g4f only. Set MWAPI_API_KEY for production AI.'
    );
  }
  if (key.length < 20 && key !== 'dummy' && key !== 'anonymous') {
    console.warn('[ai] API key looks unusually short:', redactSecret(key));
  }
}

let _client: OpenAI | null = null;
let _clientKey = '';
let _clientBase = '';

function getClient(): OpenAI {
  assertUsableKey();
  const key = apiKey();
  const base = baseUrl();
  if (_client && _clientKey === key && _clientBase === base) return _client;
  const anonymous = key === 'dummy' || key === 'anonymous';
  _clientKey = key;
  _clientBase = base;
  _client = new OpenAI({
    apiKey: anonymous ? 'unused' : key,
    baseURL: base,
    fetch: (async (url: any, init?: any) => {
      const headers = new Headers(init?.headers || {});
      if (anonymous) {
        headers.delete('Authorization');
      }
      return globalThis.fetch(url, { ...init, headers });
    }) as any,
  });
  return _client;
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
  skipQueue?: boolean;
  primaryOnly?: boolean;
  /** fast = JSON/tags; kurdish = Sorani/Badini (default). */
  taskType?: AiTaskType;
  dialect?: string | KurdishDialect | null;
  /** Skip SHA-256 response cache. */
  skipResponseCache?: boolean;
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
  return /429|402|5\d\d|queue full|rate.?limit|timeout|aborted|try again|RESOURCE_EXHAUSTED|unavailable|overloaded|server error/i.test(
    msg
  );
}

/** Haiku on this gateway rejects any temperature other than its own default. */
function rejectsCustomTemperature(msg: string): boolean {
  return /non-default temperature/i.test(msg);
}

function looksLikeProviderJunk(text: string): boolean {
  const t = String(text || '');
  if (!t.trim()) return true;
  if (/请求过多|限流|过两分钟|aichatos|目前限制了每小时/i.test(t)) return true;
  if (/PaymentRequired|No cake credits|Queue full|API key budget/i.test(t))
    return true;
  return false;
}

function promptCacheEnabled(): boolean {
  const v = String(ENV.AI_PROMPT_CACHE ?? '1').trim().toLowerCase();
  return v !== '0' && v !== 'false' && v !== 'off';
}

function responseCacheEnabled(): boolean {
  const v = String(ENV.AI_RESPONSE_CACHE ?? '1').trim().toLowerCase();
  return v !== '0' && v !== 'false' && v !== 'off';
}

function systemContentForCache(system: string): OpenAI.Chat.ChatCompletionMessageParam {
  if (promptCacheEnabled() && (isMwapiEndpoint(baseUrl()) || !isGoogleEndpoint(baseUrl()))) {
    // Anthropic-style ephemeral cache_control — MWAPI / Claude proxies honor this.
    return {
      role: 'system',
      content: [
        {
          type: 'text',
          text: system,
          cache_control: { type: 'ephemeral' },
        } as any,
      ],
    } as any;
  }
  return { role: 'system', content: system };
}

function maybeNormalizeOutput(
  text: string,
  taskType: AiTaskType,
  dialect?: string | null
): string {
  if (taskType !== 'kurdish' && !dialect) return text;
  // Normalize Arabic-script Kurdish; leave Latin/JSON mostly alone if no Arabic letters.
  if (!/[\u0600-\u06FF]/.test(text)) return text;
  try {
    const obj = extractJsonObject(text);
    if (obj && typeof obj === 'object') {
      const walk = (v: unknown): unknown => {
        if (typeof v === 'string') return normalizeKurdishText(v);
        if (Array.isArray(v)) return v.map(walk);
        if (v && typeof v === 'object') {
          const out: Record<string, unknown> = {};
          for (const [k, val] of Object.entries(v as Record<string, unknown>)) {
            out[k] = walk(val);
          }
          return out;
        }
        return v;
      };
      return JSON.stringify(walk(obj));
    }
  } catch {
    /* plain text */
  }
  return normalizeKurdishText(text);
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
  taskType?: AiTaskType;
  dialect?: string | KurdishDialect | null;
  skipResponseCache?: boolean;
};

async function geminiChatCompletions(opts: GeminiChatOpts): Promise<string> {
  if (!geminiConfigured()) {
    assertUsableKey();
    throw new Error('AI endpoint disabled');
  }

  const taskType: AiTaskType = opts.taskType || 'kurdish';
  const dialect = resolveKurdishDialect(opts.dialect);

  const run = async () => {
    let system = opts.system?.trim() || '';
    let lawsBlock = '';
    if (!system) {
      system =
        taskType === 'fast'
          ? buildFastSystemPrompt()
          : buildKurdishSystemPrompt(dialect);
    } else if (taskType === 'kurdish' && !systemAlreadyHasKurdishLaws(system)) {
      // Separate cached laws block (MWAPI ephemeral) from task system — cheaper.
      lawsBlock = buildKurdishSystemPrompt(dialect);
    }

    const messages: OpenAI.Chat.ChatCompletionMessageParam[] = [];
    if (lawsBlock) {
      messages.push(systemContentForCache(lawsBlock));
    }
    if (system) {
      // Task system also cached when stable (shopping prompt is repeated).
      messages.push(systemContentForCache(system));
    }
    for (const m of opts.messages) {
      const content = String(m.content || '').trim();
      if (!content) continue;
      if (m.role === 'system') {
        messages.push(systemContentForCache(content));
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
    const models = opts.primaryOnly
      ? [modelChainFor(taskType)[0]!]
      : modelChainFor(taskType);
    const userBlob = opts.messages
      .filter((m) => m.role === 'user')
      .map((m) => m.content)
      .join('\n');
    const cacheKey =
      responseCacheEnabled() && !opts.skipResponseCache
        ? aiCacheKey({
            model: models.join(','),
            taskType,
            dialect,
            normalizedInput: `${lawsBlock}\n${system}\n${userBlob}`,
          })
        : null;
    if (cacheKey) {
      const hit = aiCacheGet(cacheKey);
      if (hit != null) return maybeNormalizeOutput(hit, taskType, dialect);
    }

    let lastErr: Error | null = null;
    let omitTemperature = false;
    let tokenFloor = opts.maxTokens ?? 0;
    const defaultTimeout = opts.skipQueue ? 20000 : 45000;

    for (let mi = 0; mi < models.length; mi++) {
      const model = models[mi]!;
      const defaultMax = Number(ENV.AI_MAX_TOKENS_DEFAULT || 280) || 280;
      const body: Record<string, unknown> = {
        model,
        messages,
        max_tokens: Math.max(opts.maxTokens ?? defaultMax, tokenFloor),
      };
      if (!omitTemperature && opts.temperature != null) {
        body.temperature = opts.temperature;
      }
      if (provider && isG4fStyleEndpoint(baseUrl())) {
        body.provider = provider;
      }

      const ctrl = new AbortController();
      const timer = setTimeout(
        () => ctrl.abort(),
        opts.timeoutMs ?? defaultTimeout
      );
      try {
        const completion = await getClient().chat.completions.create(
          body as unknown as OpenAI.Chat.ChatCompletionCreateParamsNonStreaming,
          { signal: ctrl.signal }
        );
        const text = String(
          completion.choices?.[0]?.message?.content || ''
        ).trim();
        if (looksLikeProviderJunk(text)) {
          // A tiny budget is spent on hidden reasoning and the reply comes back empty.
          if (!text.trim() && tokenFloor < 420) {
            tokenFloor = 420;
            mi -= 1;
            continue;
          }
          lastErr = new Error(text.slice(0, 120) || 'Provider rate-limited');
          if (mi === models.length - 1) break;
          await sleep(400 + mi * 200);
          continue;
        }
        const out = maybeNormalizeOutput(text, taskType, dialect);
        if (cacheKey) aiCacheSet(cacheKey, out);
        return out;
      } catch (err: any) {
        if (err?.name === 'AbortError') {
          lastErr = new Error('AI request timed out');
        } else {
          const status = err?.status || err?.statusCode || '';
          const msg =
            err?.error?.message || err?.message || 'AI request failed';
          lastErr = new Error(String(`${status} ${msg}`).trim().slice(0, 300));
        }
        if (!omitTemperature && rejectsCustomTemperature(lastErr.message)) {
          omitTemperature = true;
          mi -= 1;
          continue;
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

export async function geminiGenerateText(
  opts: GeminiGenerateOpts
): Promise<string> {
  return geminiChatCompletions({
    system: opts.system,
    messages: [{ role: 'user', content: opts.prompt }],
    temperature: opts.temperature,
    timeoutMs: opts.timeoutMs,
    maxTokens: opts.maxTokens,
    skipQueue: opts.skipQueue,
    primaryOnly: opts.primaryOnly,
    taskType: opts.taskType,
    dialect: opts.dialect,
    skipResponseCache: opts.skipResponseCache,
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
    taskType: opts.taskType || 'fast',
    prompt: `${opts.prompt}\nJSON only.`,
  });
  const parsed = extractJsonObject(text);
  if (parsed == null) {
    throw new Error('AI returned non-JSON');
  }
  return parsed as T;
}

export {
  buildKurdishSystemPrompt,
  buildFastSystemPrompt,
  normalizeKurdishText,
  resolveKurdishDialect,
  modelChain,
};
