import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lani_design/lani_design.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('QA runtime — wordmark', () {
    test('Ocean brand primary matches buyer L logo', () {
      expect(LaniBrandWordmark.ocean, const Color(0xFF2563EB));
    });

    testWidgets('BrandWordmark paints full Lani Center lockup text', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: BrandWordmark(height: 40)),
        ),
      );
      await tester.pump();
      expect(find.text('Lani Center'), findsOneWidget);
    });
  });

  group('QA runtime — Iraq phone + RTL + l10n', () {
    test('iraqPhone accepts 07xxxxxxxxx and +964', () {
      expect(InputValidators.iraqPhone('07711095000', 'bad'), isNull);
      expect(InputValidators.iraqPhone('+9647711095000', 'bad'), isNull);
      expect(InputValidators.iraqPhone('7711095000', 'bad'), isNull);
      expect(InputValidators.iraqPhone('123', 'bad'), 'bad');
      expect(InputValidators.iraqPhone('', 'bad'), 'bad');
    });

    test('ckb and ar are RTL; en is LTR', () {
      expect(AppLang.ckb.direction, TextDirection.rtl);
      expect(AppLang.ar.direction, TextDirection.rtl);
      expect(AppLang.en.direction, TextDirection.ltr);
    });

    test('guest + offline + auth keys exist in all locales', () async {
      const keys = [
        'offline_checkout_blocked',
        'profile_guest_name',
        'profile_guest_hint',
        'sign_in_register',
        'auth_orders',
        'auth_checkout',
      ];
      for (final lang in AppLang.values) {
        final s = await AppStrings.load(lang);
        for (final k in keys) {
          final v = s.t(k);
          expect(v, isNot(equals(k)), reason: '$k missing in ${lang.code}');
          expect(v.trim(), isNotEmpty);
        }
      }
    });
  });

  group('QA runtime — guest hero + RTL layout', () {
    test('guest profile + sign-in strings resolve in en/ckb/ar', () async {
      for (final lang in [AppLang.en, AppLang.ckb, AppLang.ar]) {
        final s = await AppStrings.load(lang);
        for (final k in [
          'profile_guest_name',
          'profile_guest_hint',
          'sign_in_register',
          'auth_checkout',
          'sign_in',
        ]) {
          final v = s.t(k);
          expect(v, isNot(equals(k)), reason: '$k missing in ${lang.code}');
          expect(v.trim(), isNotEmpty);
        }
      }
    });

    test('ckb/ar textDirection is RTL for Directionality wiring', () {
      expect(AppLang.ckb.direction, TextDirection.rtl);
      expect(AppLang.ar.direction, TextDirection.rtl);
      expect(AppLang.en.direction, TextDirection.ltr);
    });
  });

  group('QA runtime — deep links / router', () {
    bool hasPath(List<RouteBase> routes, String path) {
      for (final r in routes) {
        if (r is GoRoute) {
          if (r.path == path) return true;
          if (hasPath(r.routes, path)) return true;
        } else if (r is ShellRoute) {
          if (hasPath(r.routes, path)) return true;
        }
      }
      return false;
    }

    test('router includes auth-gated order and checkout deep-link paths', () {
      final router = createRouter();
      final routes = router.configuration.routes;
      expect(hasPath(routes, '/orders'), isTrue);
      expect(hasPath(routes, '/orders/:id'), isTrue);
      expect(hasPath(routes, '/checkout'), isTrue);
      expect(hasPath(routes, '/addresses'), isTrue);
      expect(hasPath(routes, '/profile'), isTrue);
      expect(hasPath(routes, '/support/chat'), isTrue);
    });
  });
}
