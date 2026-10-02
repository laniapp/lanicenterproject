// File: server/src/services/payments/demoMode.ts
import { ENV } from '../../config/env.js';
import { OFFICIAL_SANDBOX } from './sandboxDefaults.js';
import type { PaymentMethodId, ProviderCredentials } from './types.js';

export function paymentsDemoEnabled(): boolean {
  const v = String(ENV.PAYMENTS_DEMO || '').trim().toLowerCase();
  return v === '1' || v === 'true' || v === 'yes';
}

export function isProviderSandboxEnv(
  method: Exclude<PaymentMethodId, 'COD'>
): boolean {
  switch (method) {
    case 'FIB':
      return ENV.FIB_ENV !== 'prod';
    case 'FASTPAY':
      return ENV.FASTPAY_ENV !== 'production';
    case 'ZAIN':
      return ENV.ZAINCASH_ENV !== 'production';
    case 'QI':
      return String(ENV.QI_ENV || '').trim().toLowerCase() !== 'production';
    case 'ASIAPAY': {
      const ap = String(ENV.ASIAPAY_ENV || 'sandbox').trim().toLowerCase();
      return ap === 'sandbox' || ap === 'demo' || ap === '';
    }
    default:
      return false;
  }
}

/** True when real merchant credentials are configured (not doc samples / placeholders). */
export function hasLiveProviderCredentials(
  method: Exclude<PaymentMethodId, 'COD'>
): boolean {
  switch (method) {
    case 'FIB':
      return !!(
        String(ENV.FIB_CLIENT_ID || '').trim() &&
        String(ENV.FIB_CLIENT_SECRET || '').trim()
      );
    case 'ASIAPAY':
      return !!(
        String(ENV.ASIAPAY_APP_KEY || '').trim() &&
        String(ENV.ASIAPAY_APP_SECRET || '').trim() &&
        String(ENV.ASIAPAY_PRIVATE_KEY || '').trim()
      );
    case 'FASTPAY': {
      const storeId = String(
        ENV.FASTPAY_STORE_ID || OFFICIAL_SANDBOX.FASTPAY.storeId
      ).trim();
      const storePassword = String(
        ENV.FASTPAY_STORE_PASSWORD || OFFICIAL_SANDBOX.FASTPAY.storePassword
      ).trim();
      if (!storeId || !storePassword) return false;
      const isDocSample =
        storeId === OFFICIAL_SANDBOX.FASTPAY.storeId &&
        storePassword === OFFICIAL_SANDBOX.FASTPAY.storePassword;
      return !isDocSample;
    }
    case 'QI': {
      const qiEnv = String(ENV.QI_ENV || '').trim().toLowerCase();
      if (qiEnv === 'sandbox') return true;
      return !!(
        String(ENV.QI_MERCHANT_ID || '').trim() &&
        String(ENV.QI_SECRET || '').trim()
      );
    }
    case 'ZAIN':
      return !!(
        (String(ENV.ZAINCASH_CLIENT_ID || '').trim() &&
          String(ENV.ZAINCASH_CLIENT_SECRET || '').trim()) ||
        (String(ENV.ZAINCASH_MERCHANT_ID || '').trim() &&
          String(ENV.ZAINCASH_SECRET || '').trim())
      );
    default:
      return false;
  }
}

export function sandboxListingCredentials(): ProviderCredentials {
  return { accountId: 'sandbox', apiKey: 'sandbox' };
}

export function providerDemoEnabled(
  method: Exclude<PaymentMethodId, 'COD'>
): boolean {
  if (paymentsDemoEnabled()) return true;
  switch (method) {
    case 'QI':
      if (String(ENV.QI_ENV || '').trim().toLowerCase() === 'demo') return true;
      break;
    case 'ASIAPAY':
      if (String(ENV.ASIAPAY_ENV || '').trim().toLowerCase() === 'demo') {
        return true;
      }
      break;
    case 'ZAIN':
      if (String(ENV.ZAINCASH_ENV || '').trim().toLowerCase() === 'demo') {
        return true;
      }
      break;
    case 'FIB':
      if (String(ENV.FIB_ENV || '').trim().toLowerCase() === 'demo') return true;
      break;
    case 'FASTPAY':
      if (String(ENV.FASTPAY_ENV || '').trim().toLowerCase() === 'demo') {
        return true;
      }
      break;
    default:
      break;
  }
  return isProviderSandboxEnv(method) && !hasLiveProviderCredentials(method);
}

export function providerDisplayName(
  method: Exclude<PaymentMethodId, 'COD'>
): string {
  switch (method) {
    case 'FIB':
      return 'FIB';
    case 'FASTPAY':
      return 'FastPay';
    case 'ZAIN':
      return 'ZainCash';
    case 'QI':
      return 'SuperQi';
    case 'ASIAPAY':
      return 'AsiaPay';
    default:
      return method;
  }
}

export function normalizeDemoProvider(raw: string): Exclude<PaymentMethodId, 'COD'> | null {
  const p = String(raw || '')
    .trim()
    .toUpperCase()
    .replace(/-/g, '');
  if (p === 'SUPERQI') return 'QI';
  if (p === 'FIB' || p === 'FASTPAY' || p === 'ZAIN' || p === 'QI' || p === 'ASIAPAY') {
    return p;
  }
  return null;
}
