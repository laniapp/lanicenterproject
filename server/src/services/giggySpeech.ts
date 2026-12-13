/** Giggy هەڤین. The key stays in the server environment. Never log it. */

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
    body: JSON.stringify({
      text: spoken,
      voice_id: HEVIN_VOICE_ID,
      model_id: 'giggyspeech',
      mode: 'fast',
      output_format: 'mp3_24000_160',
    }),
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) throw fail(502, 'err_ai_speech');
  const audio = Buffer.from(await res.arrayBuffer());
  if (audio.length < 32) throw fail(502, 'err_ai_speech');
  return audio;
}
