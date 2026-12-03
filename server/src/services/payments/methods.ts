// File: server/src/services/payments/methods.ts
import { ENV } from '../../config/env.js';
import { prisma } from '../../db.js';
import { providerDemoEnabled, sandboxListingCredentials } from './demoMode.js';
import { OFFICIAL_SANDBOX } from './sandboxDefaults.js';
import type { PaymentMethodId, PublicPaymentMethod, ProviderCredentials } from './types.js';

const METHOD_META: Record<
  Exclude<PaymentMethodId, 'COD'>,
  { label: string; connectedKey: string; accountKey: string; apiKeyKey: string }
> = {
  FIB: {
    label: 'FIB',
    connectedKey: 'walletFibConnected',
    accountKey: 'walletFibAccountId',
    apiKeyKey: 'walletFibApiKey'
  },
  FASTPAY: {
    label: 'FastPay',
    connectedKey: 'walletFastPayConnected',
    accountKey: 'walletFastPayAccountId',
    apiKeyKey: 'walletFastPayApiKey'
  },
  ZAIN: {
    label: 'ZainCash',
    connectedKey: 'walletZainConnected',
    accountKey: 'walletZainAccountId',
    apiKeyKey: 'walletZainApiKey'
  },
  QI: {
    label: 'SuperQi',
    connectedKey: 'walletQiConnected',
    accountKey: 'walletQiAccountId',
    apiKeyKey: 'walletQiApiKey'
  },
  ASIAPAY: {
    label: 'AsiaPay',
    connectedKey: 'walletAsiaPayConnected',
    accountKey: 'walletAsiaPayAccountId',
    apiKeyKey: 'walletAsiaPayApiKey'
  }
};

/** Storefront-wide merchant keys from server/.env (single-tenant / fallback). */
function envCredentials(
  method: Exclude<PaymentMethodId, 'COD'>
): ProviderCredentials | null {
  if (providerDemoEnabled(method)) {
    return { accountId: 'demo', apiKey: 'demo' };
  }
  if (method === 'FIB') {
    const fibEnv = String(ENV.FIB_ENV || 'stage').trim().toLowerCase();
    const accountId = String(
      ENV.FIB_CLIENT_ID || OFFICIAL_SANDBOX.FIB.clientId
    ).trim();
    const apiKey = String(
      ENV.FIB_CLIENT_SECRET || OFFICIAL_SANDBOX.FIB.clientSecret
    ).trim();
    if (accountId && apiKey) return { accountId, apiKey };
    if (fibEnv === 'stage' || fibEnv === 'sandbox') {
      return sandboxListingCredentials();
    }
  }
  if (method === 'FASTPAY') {
    const fpEnv = String(ENV.FASTPAY_ENV || 'sandbox').trim().toLowerCase();
    const sandbox = fpEnv === 'sandbox' || fpEnv === 'staging';
    const accountId = String(
      ENV.FASTPAY_STORE_ID || (sandbox ? OFFICIAL_SANDBOX.FASTPAY.storeId : '')
    ).trim();
    const apiKey = String(
      ENV.FASTPAY_STORE_PASSWORD ||
        (sandbox ? OFFICIAL_SANDBOX.FASTPAY.storePassword : '')
    ).trim();
    if (accountId && apiKey) return { accountId, apiKey };
    if (fpEnv === 'sandbox' || fpEnv === 'staging') {
      return sandboxListingCredentials();
    }
  }
  if (method === 'ZAIN') {
    const sandbox = ENV.ZAINCASH_ENV !== 'production';
    const v2Id = String(
      ENV.ZAINCASH_CLIENT_ID || (sandbox ? OFFICIAL_SANDBOX.ZAIN.clientId : '')
    ).trim();
    const v2Secret = String(
      ENV.ZAINCASH_CLIENT_SECRET ||
        (sandbox ? OFFICIAL_SANDBOX.ZAIN.clientSecret : '')
    ).trim();
    if (v2Id && v2Secret) return { accountId: v2Id, apiKey: v2Secret };
    // Legacy merchantId + JWT secret.
    const accountId = String(ENV.ZAINCASH_MERCHANT_ID || '').trim();
    const apiKey = String(ENV.ZAINCASH_SECRET || '').trim();
    if (accountId && apiKey) return { accountId, apiKey };
  }
  if (method === 'QI') {
    const qiEnv = String(ENV.QI_ENV || '').trim().toLowerCase();
    if (qiEnv === 'sandbox') {
      return {
        accountId: String(
          ENV.QI_MERCHANT_ID || OFFICIAL_SANDBOX.QI.merchantId
        ).trim(),
        apiKey: String(ENV.QI_SECRET || OFFICIAL_SANDBOX.QI.secret).trim()
      };
    }
    const accountId = String(ENV.QI_MERCHANT_ID || '').trim();
    const apiKey = String(ENV.QI_SECRET || '').trim();
    if (accountId && apiKey) return { accountId, apiKey };
  }
  if (method === 'ASIAPAY') {
    const apEnv = String(ENV.ASIAPAY_ENV || 'sandbox').trim().toLowerCase();
    const accountId = String(
      ENV.ASIAPAY_MERCH_CODE || OFFICIAL_SANDBOX.ASIAPAY.merchCode
    ).trim();
    const apiKey = String(
      ENV.ASIAPAY_APP_SECRET || OFFICIAL_SANDBOX.ASIAPAY.appSecret
    ).trim();
    const appKey = String(
      ENV.ASIAPAY_APP_KEY || OFFICIAL_SANDBOX.ASIAPAY.appKey
    ).trim();
    const privateKey = String(
      ENV.ASIAPAY_PRIVATE_KEY || OFFICIAL_SANDBOX.ASIAPAY.privateKey
    ).trim();
    const appId = String(
      ENV.ASIAPAY_APP_ID || OFFICIAL_SANDBOX.ASIAPAY.appId
    ).trim();
    if (accountId && apiKey && appKey && privateKey && appId) {
      return { accountId, apiKey };
    }
    if (apEnv === 'sandbox' || apEnv === 'demo' || apEnv === '') {
      return sandboxListingCredentials();
    }
  }
  return null;
}

export async function loadOrgSettingsMap(sellerId: string) {
  const prefix = `seller:${sellerId}:`;
  const [globalRows, orgRows] = await Promise.all([
    prisma.setting.findMany({
      where: {
        key: {
          in: Object.values(METHOD_META).flatMap((m) => [
            m.connectedKey,
            m.accountKey,
            m.apiKeyKey
          ])
        }
      }
    }),
    prisma.setting.findMany({ where: { key: { startsWith: prefix } } })
  ]);
  const map = new Map<string, string>();
  for (const row of globalRows) map.set(row.key, row.value);
  for (const row of orgRows) {
    map.set(row.key.slice(prefix.length), row.value);
  }
  return map;
}

export function credentialsFor(
  method: Exclude<PaymentMethodId, 'COD'>,
  settings: Map<string, string>
): ProviderCredentials | null {
  const meta = METHOD_META[method];
  const connected = String(settings.get(meta.connectedKey) || '').toLowerCase() === 'true';
  const accountId = String(settings.get(meta.accountKey) || '').trim();
  const apiKey = String(settings.get(meta.apiKeyKey) || '').trim();
  if (connected && accountId && apiKey) return { accountId, apiKey };
  return envCredentials(method);
}

export async function listPublicPaymentMethods(
  sellerId: string,
  lang: 'ckb' | 'en' | 'ar' = 'ckb'
): Promise<PublicPaymentMethod[]> {
  const settings = await loadOrgSettingsMap(sellerId);
  const codLabel =
    lang === 'ar'
      ? 'الدفع عند الاستلام (COD)'
      : lang === 'en'
        ? 'Cash on delivery (COD)'
        : 'پارەدان لە کاتی گەیاندن (COD)';
  const methods: PublicPaymentMethod[] = [
    { id: 'COD', label: codLabel, type: 'cod' }
  ];
  for (const id of Object.keys(METHOD_META) as Array<Exclude<PaymentMethodId, 'COD'>>) {
    if (credentialsFor(id, settings)) {
      let label = METHOD_META[id].label;
      if (id === 'QI') {
        label =
          lang === 'ar'
            ? 'الدفع عبر SuperQi'
            : lang === 'en'
              ? 'Pay with SuperQi'
              : 'پارەدان لە ڕێگەی SuperQi';
      }
      if (id === 'ASIAPAY') {
        label =
          lang === 'ar'
            ? 'الدفع عبر AsiaPay'
            : lang === 'en'
              ? 'Pay with AsiaPay'
              : 'پارەدان لە ڕێگەی AsiaPay';
      }
      methods.push({ id, label, type: 'wallet' });
    }
  }
  return methods;
}

export function isOnlineMethod(method: string): method is Exclude<PaymentMethodId, 'COD'> {
  return (
    method === 'FIB' ||
    method === 'FASTPAY' ||
    method === 'ZAIN' ||
    method === 'QI' ||
    method === 'ASIAPAY'
  );
}

export function normalizePaymentMethod(raw: unknown): PaymentMethodId {
  const m = String(raw || 'COD').toUpperCase();
  if (
    m === 'FIB' ||
    m === 'FASTPAY' ||
    m === 'ZAIN' ||
    m === 'QI' ||
    m === 'ASIAPAY' ||
    m === 'COD'
  ) {
    return m;
  }
  return 'COD';
}
