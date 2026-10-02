/// Official wallet / payment provider logos under `assets/payments/`.
class PaymentAssets {
  PaymentAssets._();

  static const String qi = 'assets/payments/qi.png';
  static const String fib = 'assets/payments/fib.png';
  static const String fastpay = 'assets/payments/fastpay.png';
  static const String asiapay = 'assets/payments/asiapay.png';
  static const String zain = 'assets/payments/zain.png';

  /// Returns bundled logo path for a provider id, or null for COD / unknown.
  static String? logoFor(String providerId) {
    switch (providerId.toUpperCase()) {
      case 'QI':
        return qi;
      case 'FIB':
        return fib;
      case 'FASTPAY':
        return fastpay;
      case 'ASIAPAY':
        return asiapay;
      case 'ZAIN':
        return zain;
      default:
        return null;
    }
  }
}
