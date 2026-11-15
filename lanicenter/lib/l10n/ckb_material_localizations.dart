// File: lib/l10n/ckb_material_localizations.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

/// Kurdish Material strings. Framework has no `ckb` bundle, so we used to
/// map ckb → `ar` and got Arabic tooltips (رجوع, رفض, tab labels).
class LaniCkbMaterialLocalizations extends MaterialLocalizationAr {
  const LaniCkbMaterialLocalizations({
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  }) : super(localeName: 'ckb');

  @override
  String get backButtonTooltip => 'گەڕانەوە';

  @override
  String get closeButtonTooltip => 'داخستن';

  @override
  String get closeButtonLabel => 'داخستن';

  @override
  String get cancelButtonLabel => 'ھەڵوەشاندنەوە';

  @override
  String get okButtonLabel => 'باشە';

  @override
  String get modalBarrierDismissLabel => 'داخستن';

  @override
  String get moreButtonTooltip => 'زیاتر';

  @override
  String get showMenuTooltip => 'مێنو';

  @override
  String get deleteButtonTooltip => 'سڕینەوە';

  @override
  String get clearButtonTooltip => 'سڕینەوە';

  @override
  String get popupMenuLabel => 'مێنو';

  @override
  String get dialogLabel => ' pecاوگۆڕ';

  @override
  String get alertDialogLabel => 'ئاگاداری';

  @override
  String tabLabel({required int tabIndex, required int tabCount}) {
    return 'تاب $tabIndex لە $tabCount';
  }
}

class LaniCkbMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const LaniCkbMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ckb';

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    // `ar` DateFormat / NumberFormat emit Eastern digits (١٢٣). Use `en`.
    const latin = 'en';
    return SynchronousFuture<MaterialLocalizations>(
      LaniCkbMaterialLocalizations(
        fullYearFormat: intl.DateFormat.y(latin),
        compactDateFormat: intl.DateFormat.yMd(latin),
        shortDateFormat: intl.DateFormat.yMMMd(latin),
        mediumDateFormat: intl.DateFormat.MMMEd(latin),
        longDateFormat: intl.DateFormat.yMMMMEEEEd(latin),
        yearMonthFormat: intl.DateFormat.yMMMM(latin),
        shortMonthDayFormat: intl.DateFormat.MMMd(latin),
        decimalFormat: intl.NumberFormat.decimalPattern(latin),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', latin),
      ),
    );
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) =>
      false;
}

/// Arabic UI keeps Arabic labels, but dates and counts stay 123 not ١٢٣.
class LaniArMaterialLocalizations extends MaterialLocalizationAr {
  const LaniArMaterialLocalizations({
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  }) : super(localeName: 'ar');
}

class LaniArMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const LaniArMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    const latin = 'en';
    return SynchronousFuture<MaterialLocalizations>(
      LaniArMaterialLocalizations(
        fullYearFormat: intl.DateFormat.y(latin),
        compactDateFormat: intl.DateFormat.yMd(latin),
        shortDateFormat: intl.DateFormat.yMMMd(latin),
        mediumDateFormat: intl.DateFormat.MMMEd(latin),
        longDateFormat: intl.DateFormat.yMMMMEEEEd(latin),
        yearMonthFormat: intl.DateFormat.yMMMM(latin),
        shortMonthDayFormat: intl.DateFormat.MMMd(latin),
        decimalFormat: intl.NumberFormat.decimalPattern(latin),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', latin),
      ),
    );
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) =>
      false;
}
