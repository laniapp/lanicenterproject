/**
 * Online wallets and the Lani wallet take one supplier per checkout.
 * Cash on delivery can still split a cart across suppliers.
 */
const ONLINE_METHODS = ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY'] as const;

export function isOnlineCheckoutMethod(method: string): boolean {
  return (ONLINE_METHODS as readonly string[]).includes(method);
}

export function requiresSingleSellerCheckout(method: string): boolean {
  return isOnlineCheckoutMethod(method) || method === 'WALLET';
}
