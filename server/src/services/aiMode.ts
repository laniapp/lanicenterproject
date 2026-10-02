/**
 * Language helpers — catalog + dialect jobs use Gemini only.
 * Free Google Translate (gtx) is emergency-only: FREE_GOOGLE_TRANSLATE=1.
 */
import { ENV } from '../config/env.js';
import { geminiConfigured } from './geminiClient.js';

/** Free Google Translate — default OFF. Language jobs must use Gemini. */
export function allowFreeGoogleTranslate(): boolean {
  const flag = String(ENV.FREE_GOOGLE_TRANSLATE ?? process.env.FREE_GOOGLE_TRANSLATE ?? '0')
    .trim()
    .toLowerCase();
  return flag === '1' || flag === 'true' || flag === 'on';
}

/** Gemini for product/category translate + dialect normalize + AI chat. */
export function allowGeminiTranslate(): boolean {
  return geminiConfigured();
}

/** Language jobs always prefer Gemini when configured. */
export function requireGeminiForLanguage(): boolean {
  return geminiConfigured();
}
