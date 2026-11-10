/**
 * Self-hosted ntfy push (free, no Firebase).
 * Publish: POST {base}/{topic} with Title / body.
 * Apps subscribe via SSE to the same topic (or the ntfy Android app).
 */
import { ENV } from '../config/env.js';

function trimSlash(u: string): string {
  return String(u || '').trim().replace(/\/+$/, '');
}

/** Internal URL the API uses to publish (often localhost / docker). */
export function ntfyPublishBaseUrl(): string {
  return trimSlash(ENV.NTFY_BASE_URL || '');
}

/** Public URL apps use to subscribe (tunnel / domain). Falls back to publish URL. */
export function ntfyPublicBaseUrl(): string {
  return trimSlash(ENV.NTFY_PUBLIC_URL || ENV.NTFY_BASE_URL || '');
}

export function ntfyEnabled(): boolean {
  const flag = String(ENV.NTFY_ENABLED ?? '1').trim().toLowerCase();
  if (flag === '0' || flag === 'false' || flag === 'off') return false;
  return Boolean(ntfyPublishBaseUrl());
}

/** When ntfy is on, still send FCM for killed-app delivery. */
export function ntfyFallbackFcm(): boolean {
  return true;
}

export function ntfyConfigured(): boolean {
  return ntfyEnabled() && Boolean(ntfyPublishBaseUrl());
}

/** Stable topic per buyer (ntfy: alphanumeric + _ -). */
export function ntfyTopicForBuyer(buyerId: string): string {
  const id = String(buyerId || '')
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, '')
    .slice(0, 64);
  return id ? `lani-b-${id}` : 'lani-b-unknown';
}

export function ntfyTopicForSellerStaff(staffId: string): string {
  const id = String(staffId || '')
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, '')
    .slice(0, 64);
  return id ? `lani-s-${id}` : 'lani-s-unknown';
}

export type NtfySendResult = 'ok' | 'error' | 'skipped';

export async function sendNtfy(opts: {
  topic: string;
  title: string;
  body: string;
  data?: Record<string, string>;
  priority?: number;
}): Promise<NtfySendResult> {
  if (!ntfyConfigured()) return 'skipped';
  const topic = String(opts.topic || '')
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, '');
  if (!topic) return 'error';

  const base = ntfyPublishBaseUrl();
  const token = String(ENV.NTFY_TOKEN || '').trim();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json; charset=utf-8'
  };
  if (token) headers.Authorization = `Bearer ${token}`;

  const data = opts.data || {};
  // Title must travel in the JSON body. A Title header is Latin-1 only, so
  // Sorani and Badini were thrown away before ntfy saw them.
  const extras =
    Object.keys(data).length > 0 ? `\n\n${JSON.stringify(data)}` : '';
  const message = `${String(opts.body || '').slice(0, 2000)}${extras}`;
  const payload: Record<string, unknown> = {
    topic,
    title: String(opts.title || 'Lani Center').slice(0, 250),
    message,
    priority: opts.priority ?? 4,
    tags: ['bell']
  };
  if (data.orderId) payload.click = `lanicenter://orders/${data.orderId}`;

  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 12_000);
    const res = await fetch(base, {
      method: 'POST',
      headers,
      body: JSON.stringify(payload),
      signal: ctrl.signal
    });
    clearTimeout(timer);
    if (!res.ok) {
      const t = await res.text().catch(() => '');
      console.warn('[ntfy] send failed', res.status, t.slice(0, 160));
      return 'error';
    }
    return 'ok';
  } catch (err: any) {
    console.warn('[ntfy] send error', err?.message || err);
    return 'error';
  }
}

export function publicNtfyConfig(opts?: {
  topic?: string | null;
}): {
  enabled: boolean;
  baseUrl: string | null;
  topic: string | null;
  sseUrl: string | null;
} {
  const enabled = ntfyConfigured();
  const baseUrl = enabled ? ntfyPublicBaseUrl() || null : null;
  const topic = opts?.topic ? String(opts.topic) : null;
  return {
    enabled,
    baseUrl,
    topic,
    sseUrl:
      baseUrl && topic
        ? `${baseUrl}/${encodeURIComponent(topic)}/sse?since=latest`
        : null
  };
}
