import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/l10n/app_locale.dart';

/// Keys referenced by the manual QA matrix and auth/checkout guards.
const _qaKeys = [
  'auth_checkout',
  'auth_orders',
  'auth_profile',
  'cart_empty',
  'offline_checkout_blocked',
  'offline_banner',
  'cancel_order',
  'cancel_order_confirm',
  'place_order',
  'payment_waiting',
  'continue_payment',
  'payment_cod',
  'pay_qi',
  'pay_zain',
  'profile_guest_hint',
  'profile_guest_name',
  'sign_in',
  'shipping_at_checkout',
  'push_channel_name',
  'support_header_fallback',
  'condition_new',
  'condition_used',
];

/// Every [AppStrings.softMin] key used in lib/ must exist in all locale JSON files.
const _softMinKeys = [
  'app_name',
  'b2b_tools',
  'back',
  'badge_new',
  'chip_all_products',
  'continue_payment',
  'done',
  'filters',
  'nav_categories',
  'nav_wishlist',
  'pay_asiapay_sandbox_hint',
  'pay_demo_sandbox_hint',
  'pay_fastpay_sandbox_hint',
  'open_fib_app',
  'copy',
  'pay_fib_in_browser',
  'pay_fib_sandbox_hint',
  'pay_qi_sandbox_hint',
  'payment_waiting_qi_card',
  'qi_card_section',
  'qi_card_holder',
  'qi_card_holder_hint',
  'qi_card_number',
  'qi_card_cvc',
  'qi_card_expire',
  'qi_card_secure_note',
  'qi_pay_now',
  'qi_card_incomplete',
  'qi_card_declined',
  'qi_save_card',
  'error_title',
  'err_qi_card_holder',
  'err_qi_card_number',
  'err_qi_card_cvc',
  'err_qi_card_expiry',
  'err_qi_card_declined',
  'err_qi_charge_failed',
  'payment_code_copied',
  'payment_code_label',
  'payment_code_tap_copy',
  'payment_fib_scan_hint',
  'payment_link_missing',
  'payment_return_body',
  'payment_return_title',
  'payment_waiting_fib',
  'payment_waiting_inapp',
  'search_country',
  'section_best_sellers',
  'section_top_categories',
  'see_all',
  'shipping_at_checkout',
  'shipping_quote_label',
  'shop_now',
  'sort_label',
  'support_header_fallback',
  'view_cart_count',
];

Future<Map<String, String>> _loadL10n(String code) async {
  final raw = await rootBundle.loadString('assets/l10n/$code.json');
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  return decoded.map((k, v) => MapEntry(k, v.toString()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QA matrix — locale', () {
    for (final lang in AppLang.values) {
      test('${lang.code} has all critical QA l10n keys', () async {
        final map = await _loadL10n(lang.code);
        final missing =
            _qaKeys.where((k) => !map.containsKey(k) || map[k]!.trim().isEmpty);
        expect(missing, isEmpty, reason: 'missing in ${lang.code}: $missing');
      });
    }

    test('ckb and ar are RTL; en is LTR', () {
      expect(AppLang.ckb.isRtl, isTrue);
      expect(AppLang.ar.isRtl, isTrue);
      expect(AppLang.en.isRtl, isFalse);
    });

    for (final lang in AppLang.values) {
      test('${lang.code} has all softMin fallback keys', () async {
        final map = await _loadL10n(lang.code);
        final missing = _softMinKeys
            .where((k) => !map.containsKey(k) || map[k]!.trim().isEmpty);
        expect(missing, isEmpty, reason: 'softMin missing in ${lang.code}: $missing');
      });
    }
  });

  group('QA matrix — payments & orders', () {
    test('OrderLabels maps sandbox wallet providers', () {
      expect(OrderLabels.paymentProvider(null, 'COD'), 'Cash on delivery');
      expect(OrderLabels.paymentProvider(null, 'QI'), 'SuperQi');
      expect(OrderLabels.paymentProvider(null, 'ZAIN'), 'ZainCash');
    });

    test('OrderLabels payment status includes PAID/PENDING', () {
      expect(
        OrderLabels.paymentStatus(null, 'PAID').toUpperCase(),
        contains('PAID'),
      );
      expect(
        OrderLabels.paymentStatus(null, 'PENDING').toUpperCase(),
        isNotEmpty,
      );
    });
  });
}
