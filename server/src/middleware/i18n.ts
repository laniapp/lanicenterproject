import i18next from 'i18next';
import * as i18nextMiddlewareModule from 'i18next-http-middleware';
import ckb from '../locales/ckb.json' with { type: 'json' };
import en from '../locales/en.json' with { type: 'json' };
import ar from '../locales/ar.json' with { type: 'json' };
import kmr from '../locales/kmr.json' with { type: 'json' };
import bad from '../locales/bad.json' with { type: 'json' };
import hac from '../locales/hac.json' with { type: 'json' };

const i18nextMiddleware = (i18nextMiddlewareModule as any).default || i18nextMiddlewareModule;

/**
 * Locale dictionaries: ckb | kmr | bad | hac | en | ar
 */
await i18next.init({
  fallbackLng: ['ckb', 'en', 'ar'],
  preload: ['ckb', 'kmr', 'bad', 'hac', 'en', 'ar'],
  resources: {
    ckb: { translation: ckb },
    kmr: { translation: kmr },
    bad: { translation: bad },
    hac: { translation: hac },
    en: { translation: en },
    ar: { translation: ar }
  },
  detection: {
    order: ['querystring', 'cookie', 'header'],
    caches: ['cookie']
  }
});

export const i18nMiddleware = i18nextMiddleware.handle(i18next);
export default i18next;
