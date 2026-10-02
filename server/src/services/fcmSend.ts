/**
 * Firebase Cloud Messaging HTTP v1 (service account JWT).
 * Supports primary + fallback projects (buyer lanicenter-com, supplier lani-center).
 */
import fs from 'fs';
import path from 'path';
import { ENV } from '../config/env.js';

type ServiceAccount = {
  project_id?: string;
  client_email?: string;
  private_key?: string;
};

type CachedAccess = { token: string; exp: number };

const accessByProject = new Map<string, CachedAccess>();

function readSaFile(file: string): ServiceAccount | null {
  try {
    const abs = path.isAbsolute(file) ? file : path.resolve(process.cwd(), file);
    return JSON.parse(fs.readFileSync(abs, 'utf8')) as ServiceAccount;
  } catch {
    return null;
  }
}

function saValid(sa: ServiceAccount | null): sa is ServiceAccount {
  return Boolean(sa?.project_id && sa?.client_email && sa?.private_key);
}

/** Primary from env, then optional fallbacks (legacy project). */
export function loadFcmServiceAccounts(): ServiceAccount[] {
  const out: ServiceAccount[] = [];
  const seen = new Set<string>();

  const push = (sa: ServiceAccount | null) => {
    if (!saValid(sa)) return;
    const id = String(sa.project_id);
    if (seen.has(id)) return;
    seen.add(id);
    out.push(sa);
  };

  const rawJson = String(ENV.FCM_SERVICE_ACCOUNT_JSON || '').trim();
  if (rawJson) {
    try {
      push(JSON.parse(rawJson) as ServiceAccount);
    } catch {
      /* ignore */
    }
  }

  const primary = String(ENV.FCM_SERVICE_ACCOUNT_FILE || '').trim();
  if (primary) push(readSaFile(primary));

  const extra = String(process.env.FCM_SERVICE_ACCOUNT_FALLBACK_FILES || '').trim();
  const files = extra
    ? extra.split(/[,;\s]+/).map((s) => s.trim()).filter(Boolean)
    : ['secrets/firebase-adminsdk.lani-center.bak.json'];
  for (const f of files) push(readSaFile(f));

  return out;
}

export function loadFcmServiceAccount(): ServiceAccount | null {
  return loadFcmServiceAccounts()[0] || null;
}

export function isFcmConfigured(): boolean {
  return loadFcmServiceAccounts().length > 0;
}

async function getAccessToken(sa: ServiceAccount): Promise<string | null> {
  const projectId = String(sa.project_id || '');
  const now = Math.floor(Date.now() / 1000);
  const cached = accessByProject.get(projectId);
  if (cached && cached.exp > now + 60) return cached.token;

  const crypto = await import('crypto');
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT' })).toString('base64url');
  const claim = Buffer.from(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600
    })
  ).toString('base64url');
  const unsigned = `${header}.${claim}`;
  const key = String(sa.private_key || '').replace(/\\n/g, '\n');
  const sign = crypto.createSign('RSA-SHA256');
  sign.update(unsigned);
  sign.end();
  const signature = sign.sign(key).toString('base64url');
  const jwt = `${unsigned}.${signature}`;

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt
    })
  });
  const json = (await res.json().catch(() => null)) as
    | { access_token?: string; expires_in?: number }
    | null;
  if (!res.ok || !json?.access_token) return null;
  const entry = {
    token: json.access_token,
    exp: now + Number(json.expires_in || 3600)
  };
  accessByProject.set(projectId, entry);
  return entry.token;
}

export type FcmSound = 'lani_order' | 'lani_order_alarm' | 'lani_chat' | 'default';

async function sendWithSa(
  sa: ServiceAccount,
  opts: {
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
    channelId: string;
    sound: FcmSound;
  }
): Promise<'ok' | 'gone' | 'error' | 'mismatch'> {
  const access = await getAccessToken(sa);
  if (!access) return 'error';

  const sound = opts.sound === 'default' ? 'default' : opts.sound;
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${access}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        message: {
          token: opts.token,
          notification: { title: opts.title, body: opts.body },
          data: opts.data,
          android: {
            priority: 'HIGH',
            notification: {
              channel_id: opts.channelId,
              sound,
              default_vibrate_timings: true
            }
          },
          apns: {
            payload: {
              aps: {
                sound: sound === 'default' ? 'default' : `${sound}.caf`,
                badge: 1
              }
            }
          }
        }
      })
    }
  );
  if (res.ok) return 'ok';
  const errText = await res.text().catch(() => '');
  if (/SENDER_ID_MISMATCH|SenderId mismatch|PERMISSION_DENIED/i.test(errText)) {
    return 'mismatch';
  }
  if (res.status === 404 || /UNREGISTERED|INVALID_ARGUMENT|NOT_FOUND/i.test(errText)) {
    return 'gone';
  }
  console.warn('[fcm] send failed', sa.project_id, res.status, errText.slice(0, 200));
  return 'error';
}

/** Android channel ids must match Flutter LocalPush / LiveAlarm channels. */
export async function sendFcm(opts: {
  token: string;
  title: string;
  body: string;
  data: Record<string, string>;
  channelId: string;
  sound: FcmSound;
}): Promise<'ok' | 'gone' | 'error' | 'skipped'> {
  const token = String(opts.token || '').trim();
  if (!token || token.startsWith('ntfy:') || token.startsWith('lani-b-') || token.startsWith('lani-s-')) {
    return 'skipped';
  }
  const accounts = loadFcmServiceAccounts();
  if (!accounts.length) return 'error';

  let last: 'ok' | 'gone' | 'error' | 'mismatch' = 'error';
  for (const sa of accounts) {
    last = await sendWithSa(sa, opts);
    if (last === 'ok' || last === 'gone') return last;
    if (last === 'mismatch') continue;
  }
  if (last === 'mismatch') {
    console.warn('[fcm] sender mismatch on all service accounts');
  }
  return 'error';
}
