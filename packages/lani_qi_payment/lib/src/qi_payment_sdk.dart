import 'package:flutter/services.dart';

/// Official Qi Payment SDK MethodChannel name (v2.0.4 Flutter bridge).
/// See https://developers-gate.qi.iq/docs/mobile-sdk/flutter-implementation
const String kQiPaymentChannel = 'payment_sdk_flutter';

/// Payment methods the SDK can offer.
/// `ALIPAY` is Qi’s internal id for “Pay with SuperQi”.
enum QiPaymentMethodOption { CARD, ALIPAY, PAYMENT_TOKEN }

/// Who renders the method chooser.
enum QiPaymentMethodChoice { ON_SDK, ON_APP }

/// SuperQi presentation preference.
enum QiAliPayShowFirst { QR, LINK }

/// Dart ↔ native bridge for Qi Card Payment SDK.
///
/// Requires `payment-2.0.4.aar` + `emv-3ds-sdk-1.1.6.aar` under
/// `android/app/libs/` (and iOS xcframeworks). Until those are linked,
/// [isNativeAvailable] is false.
class QiPaymentSdk {
  QiPaymentSdk._();

  static const MethodChannel _channel = MethodChannel(kQiPaymentChannel);

  /// Legacy channel used by older stubs — kept for ping compatibility.
  static const MethodChannel _legacyPing = MethodChannel('payment_sdk');

  static Future<bool> get isNativeAvailable async {
    try {
      final ok = await _channel.invokeMethod<bool>('ping');
      if (ok == true) return true;
    } catch (_) {/* fall through */}
    try {
      final ok = await _legacyPing.invokeMethod<bool>('ping');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> initializeSDK({
    required String baseUrl,
    required String publicKey,
    required String terminalId,
    required String authUsername,
    required String authPassword,
    String language = 'auto',
    String theme = 'system',
    String writingDirection = 'rtl',
    List<QiPaymentMethodOption> availablePaymentMethods = const [
      QiPaymentMethodOption.CARD,
    ],
    QiPaymentMethodChoice paymentMethodChoice = QiPaymentMethodChoice.ON_APP,
    QiAliPayShowFirst aliPayShowFirst = QiAliPayShowFirst.QR,
    String? merchantName,
    String? merchantLogoUrlLight,
    String? merchantLogoUrlDark,
  }) async {
    final result = await _channel.invokeMethod<bool>('initializeSDK', {
      'baseUrl': baseUrl,
      'publicKey': publicKey,
      'terminalId': terminalId,
      'authUsername': authUsername,
      'authPassword': authPassword,
      'language': language,
      'theme': theme,
      'writingDirection': writingDirection,
      'availablePaymentMethods':
          availablePaymentMethods.map((m) => m.name).toList(),
      'paymentMethodChoice': paymentMethodChoice.name,
      'aliPayShowFirst': aliPayShowFirst.name,
      'merchantName': merchantName ?? 'Lani Center',
      'merchantLogoUrlLight': merchantLogoUrlLight ?? '',
      'merchantLogoUrlDark': merchantLogoUrlDark ?? '',
    });
    return result ?? false;
  }

  /// Presents Qi’s native card UI inside the app. Completes when the user
  /// finishes or cancels.
  static Future<Map<String, dynamic>> processPayment({
    required String paymentId,
    required String requestId,
    required double amount,
    required String currency,
    required String accountId,
    String paymentType = 'CARD',
    String? paymentToken,
    bool needPaymentToken = false,
    String tokenType = 'AUTH',
    String? additionalInfo,
  }) async {
    final result =
        await _channel.invokeMethod<Map<Object?, Object?>>('processPayment', {
      'paymentId': paymentId,
      'requestId': requestId,
      'amount': amount,
      'currency': currency,
      'accountId': accountId,
      'paymentType': paymentType,
      'paymentToken': paymentToken,
      'needPaymentToken': needPaymentToken,
      'tokenType': tokenType,
      'additionalInfo': additionalInfo,
    });
    return Map<String, dynamic>.from(result ?? {});
  }
}
