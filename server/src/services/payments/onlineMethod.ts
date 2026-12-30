import type { PaymentMethodId } from './types.js';

export function isOnlineMethod(method: string): method is Exclude<PaymentMethodId, 'COD'> {
  return (
    method === 'FIB' ||
    method === 'FASTPAY' ||
    method === 'ZAIN' ||
    method === 'QI' ||
    method === 'ASIAPAY'
  );
}
