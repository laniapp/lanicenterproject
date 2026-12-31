import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/report_brand.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'autoRateEnabled': false,
    });
  });

  test('report header uses the business name from settings', () async {
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    settings.businessName = 'بازاڕی ئازادی';
    expect(ReportBrand.businessName(settings), 'بازاڕی ئازادی');
  });

  test('empty business name falls back to Lani POS', () async {
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    settings.businessName = '   ';
    expect(ReportBrand.businessName(settings), 'Lani POS');
  });

  test('made-by credit stays a short line', () {
    final loc = AppLocalizations(const Locale('en'));
    expect(ReportBrand.madeBy(loc), 'Made by Lani POS');
  });
}
