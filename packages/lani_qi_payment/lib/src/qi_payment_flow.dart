import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'qi_payment_sdk.dart';

typedef QiHostedCheckout = Future<bool> Function({
  required BuildContext context,
  required String payUrl,
  required String title,
});

/// Qi checkout: native SDK card UI → in-app hosted form (never leaves the app
/// to an external browser when [hostedCheckout] is provided).
class QiPaymentFlow {
  QiPaymentFlow._();

  /// Runs native Qi card entry when the official SDK AARs are linked.
  /// Returns `true` if native UI was shown (success or cancel handled by SDK).
  static Future<bool> tryNative({
    required String paymentId,
    required String requestId,
    required double amountIqd,
    required String accountId,
    required String baseUrl,
    required String publicKey,
    required String terminalId,
    required String authUsername,
    required String authPassword,
    String currency = 'IQD',
    String language = 'kurdish',
  }) async {
    if (!await QiPaymentSdk.isNativeAvailable) return false;
    if (paymentId.trim().isEmpty || requestId.trim().isEmpty) return false;
    if (accountId.trim().isEmpty) return false;
    try {
      final ok = await QiPaymentSdk.initializeSDK(
        baseUrl: baseUrl,
        publicKey: publicKey,
        terminalId: terminalId,
        authUsername: authUsername,
        authPassword: authPassword,
        language: language,
        availablePaymentMethods: const [QiPaymentMethodOption.CARD],
        paymentMethodChoice: QiPaymentMethodChoice.ON_APP,
        merchantName: 'Lani Center',
      );
      if (!ok) return false;
      await QiPaymentSdk.processPayment(
        paymentId: paymentId,
        requestId: requestId,
        amount: amountIqd,
        currency: currency,
        accountId: accountId,
        paymentType: 'CARD',
      );
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openHostedInApp({
    required BuildContext context,
    required String payUrl,
    required String title,
    required QiHostedCheckout hostedCheckout,
  }) {
    final url = payUrl.trim();
    if (url.isEmpty) return Future.value(false);
    return hostedCheckout(context: context, payUrl: url, title: title);
  }
}
