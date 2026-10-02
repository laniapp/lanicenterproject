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
  String get cancelButtonLabel => 'هەڵوەشاندنەوە';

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
    const ar = 'ar';
    return SynchronousFuture<MaterialLocalizations>(
      LaniCkbMaterialLocalizations(
        fullYearFormat: intl.DateFormat.y(ar),
        compactDateFormat: intl.DateFormat.yMd(ar),
        shortDateFormat: intl.DateFormat.yMMMd(ar),
        mediumDateFormat: intl.DateFormat.MMMEd(ar),
        longDateFormat: intl.DateFormat.yMMMMEEEEd(ar),
        yearMonthFormat: intl.DateFormat.yMMMM(ar),
        shortMonthDayFormat: intl.DateFormat.MMMd(ar),
        decimalFormat: intl.NumberFormat.decimalPattern(ar),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', ar),
      ),
    );
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) =>
      false;
}
