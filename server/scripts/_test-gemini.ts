import { geminiGenerateJson, geminiConfigured } from '../src/services/geminiClient.ts';

console.log('configured', geminiConfigured());
const t0 = Date.now();
try {
  const r = await geminiGenerateJson({
    prompt: 'Return JSON {"ok":true,"n":1} only.',
    googleSearch: false,
    temperature: 0,
    timeoutMs: 20000,
  });
  console.log('ok', Date.now() - t0, 'ms', JSON.stringify(r));
} catch (e) {
  console.error('fail', Date.now() - t0, 'ms', e);
}
