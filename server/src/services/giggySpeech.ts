import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync } from 'node:fs';
import { readFile, unlink } from 'node:fs/promises';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = fileURLToPath(new URL('.', import.meta.url));

/** Giggy هەڤین when that account can speak. Otherwise the local Sorani voice. The key stays in the environment. Never log it. */

const HEVIN_VOICE_ID = '066674ea-4bd7-4ac1-bf02-e2f9a5ab103c';
const MAX_CHARS = 280;

function fail(status: number, errorKey: string): Error {
  return Object.assign(new Error('speech'), { status, errorKey });
}

export async function speakWithHevin(text: string): Promise<Buffer> {
  const key = String(process.env.GIGGY_API_KEY || '').trim();
  if (!key) throw fail(503, 'err_ai_speech');
  const spoken = text
    .replace(/[*_`#>]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, MAX_CHARS);
  if (!spoken) throw fail(400, 'err_ai_chat_empty');

  const res = await fetch('https://api.giggy.ai/v1/text-to-speech', {
    method: 'POST',
    headers: {
      'xi-api-key': key,
      'content-type': 'application/json',
    },
    body: JSON.stringify(hevinBody(spoken, false)),
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) {
    const local = await speakVekolWav(spoken);
    if (local) return local;
    throw fail(502, 'err_ai_speech');
  }
  const audio = Buffer.from(await res.arrayBuffer());
  if (audio.length < 32) {
    const local = await speakVekolWav(spoken);
    if (local) return local;
    throw fail(502, 'err_ai_speech');
  }
  return audio;
}

/** Native Central Kurdish (Vekol). Used when هەڤین has no credits. */
async function speakVekolWav(text: string): Promise<Buffer | null> {
  const home = homedir();
  const py = process.env.LANI_VEKOL_PYTHON || join(home, '.lani-voice/venv312/bin/python');
  const model = process.env.LANI_VEKOL_MODEL || join(home, '.lani-voice/vekol/model.onnx');
  const script = join(here, '../../scripts/vekol-speak.py');
  if (!existsSync(py) || !existsSync(model) || !existsSync(script)) return null;
  const out = join(tmpdir(), `lani-vekol-${randomBytes(6).toString('hex')}.wav`);
  const code = await new Promise<number>((resolve) => {
    const child = spawn(py, [script, model, out], { stdio: ['pipe', 'ignore', 'ignore'] });
    child.stdin.end(text);
    const timer = setTimeout(() => {
      child.kill();
      resolve(1);
    }, 20_000);
    child.on('error', () => {
      clearTimeout(timer);
      resolve(1);
    });
    child.on('close', (status) => {
      clearTimeout(timer);
      resolve(status ?? 1);
    });
  });
  if (code !== 0 || !existsSync(out)) return null;
  try {
    const wav = await readFile(out);
    return wav.length > 44 ? wav : null;
  } finally {
    await unlink(out).catch(() => undefined);
  }
}

/** First sound arrives before the sentence is finished. PCM 24 kHz, 16-bit, mono. */
export async function openHevinPcm(text: string): Promise<ReadableStream<Uint8Array>> {
  const key = String(process.env.GIGGY_API_KEY || '').trim();
  if (!key) throw fail(503, 'err_ai_speech');
  const spoken = text
    .replace(/[*_`#>]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, MAX_CHARS);
  if (!spoken) throw fail(400, 'err_ai_chat_empty');
  const res = await fetch('https://api.giggy.ai/v1/text-to-speech', {
    method: 'POST',
    headers: {
      'xi-api-key': key,
      'content-type': 'application/json',
    },
    body: JSON.stringify(hevinBody(spoken, true)),
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok || !res.body) throw fail(502, 'err_ai_speech');
  return res.body;
}

function hevinBody(spoken: string, stream: boolean) {
  return {
    text: spoken,
    voice_id: HEVIN_VOICE_ID,
    model_id: 'giggyspeech',
    mode: stream ? 'streaming' : 'fast',
    output_format: stream ? 'pcm_24000' : 'mp3_24000_160',
    voice_settings: {
      stability: 0.38,
      similarity_boost: 0.88,
      style: 0.62,
    },
  };
}

function writeWav(pcm: Buffer, rate: number): Buffer {
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + pcm.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(rate, 24);
  header.writeUInt32LE(rate * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([header, pcm]);
}

/** Phone recordings are often 44.1 or 48 kHz. Giggy hears 16 kHz mono. */
function to16kMono(wav: Buffer): Buffer {
  if (wav.length < 44 || wav.toString('ascii', 0, 4) !== 'RIFF') return wav;
  let offset = 12;
  let rate = 16000;
  let channels = 1;
  let bits = 16;
  let data: Buffer | null = null;
  while (offset + 8 <= wav.length) {
    const id = wav.toString('ascii', offset, offset + 4);
    const size = wav.readUInt32LE(offset + 4);
    const start = offset + 8;
    if (id === 'fmt ' && size >= 16) {
      channels = wav.readUInt16LE(start + 2);
      rate = wav.readUInt32LE(start + 4);
      bits = wav.readUInt16LE(start + 14);
    } else if (id === 'data') {
      data = wav.subarray(start, Math.min(wav.length, start + size));
      break;
    }
    offset = start + size + (size % 2);
  }
  if (!data || bits !== 16 || channels < 1 || rate < 8000) return wav;
  if (rate === 16000 && channels === 1) return wav;
  const frames = Math.floor(data.length / (2 * channels));
  const mono = new Int16Array(frames);
  for (let i = 0; i < frames; i++) {
    let sum = 0;
    for (let c = 0; c < channels; c++) {
      sum += data.readInt16LE((i * channels + c) * 2);
    }
    mono[i] = Math.round(sum / channels);
  }
  const outCount = Math.max(1, Math.round((frames * 16000) / rate));
  const pcm = Buffer.alloc(outCount * 2);
  for (let i = 0; i < outCount; i++) {
    const src = (i * rate) / 16000;
    const i0 = Math.min(frames - 1, Math.floor(src));
    const i1 = Math.min(frames - 1, i0 + 1);
    const frac = src - i0;
    const sample = mono[i0] * (1 - frac) + mono[i1] * frac;
    pcm.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(sample))), i * 2);
  }
  return writeWav(pcm, 16000);
}

function mostlyLatin(text: string): boolean {
  const latin = (text.match(/[A-Za-z]/g) || []).length;
  const arab = (text.match(/[\u0600-\u06FF]/g) || []).length;
  return latin > arab;
}

async function transcribeOnce(key: string, wav: Buffer, language: string): Promise<string> {
  const form = new FormData();
  form.append('file', new Blob([wav], { type: 'audio/wav' }), 'speech.wav');
  form.append('model', 'giggy-stt');
  form.append('language', language);
  const res = await fetch('https://api.giggy.ai/v1/audio/transcriptions', {
    method: 'POST',
    headers: { 'xi-api-key': key },
    body: form,
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) throw fail(502, 'err_ai_speech');
  const json = (await res.json()) as { text?: unknown };
  return String(json.text || '').replace(/^[\s.،,!?؟]+/, '').trim();
}

/** Kurdish speech. Giggy has no Sorani code, so Persian then Arabic, never a Latin guess. */
export async function transcribeWithGiggy(wav: Buffer): Promise<string> {
  const key = String(process.env.GIGGY_API_KEY || '').trim();
  if (!key) throw fail(503, 'err_ai_speech');
  if (wav.length < 8000 || wav.length > 2_000_000) throw fail(400, 'err_ai_chat_empty');
  const audio = to16kMono(wav);
  const [persian, arabic] = await Promise.all([
    transcribeOnce(key, audio, 'fa').catch(() => ''),
    transcribeOnce(key, audio, 'ar').catch(() => ''),
  ]);
  const persianOk = persian && !mostlyLatin(persian) ? persian : '';
  const arabicOk = arabic && !mostlyLatin(arabic) ? arabic : '';
  if (persianOk && arabicOk) return persianOk.length >= arabicOk.length ? persianOk : arabicOk;
  return persianOk || arabicOk || '';
}
